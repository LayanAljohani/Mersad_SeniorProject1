#pragma once

// Nordic UART Service. One JSON object per newline, over independently fragmented
// notifications. A separate bounded worker keeps BLE backpressure out of the IMU loop.
#include <NimBLEDevice.h>
#include <atomic>
#include "ClockProtocol.h"

constexpr char BLE_SERVICE_UUID[] = "6e400001-b5a3-f393-e0a9-e50e24dcca9e";
constexpr char BLE_RX_UUID[] = "6e400002-b5a3-f393-e0a9-e50e24dcca9e";
constexpr char BLE_TX_UUID[] = "6e400003-b5a3-f393-e0a9-e50e24dcca9e";
constexpr size_t BLE_FRAME_CAPACITY = 1536;

struct BleFrame {
  uint32_t epoch;
  uint16_t length;
  char bytes[BLE_FRAME_CAPACITY];
};

static NimBLECharacteristic* bleTx = nullptr;
static QueueHandle_t bleQueue = nullptr;
static std::atomic<bool> bleConnected{false}, bleSubscribed{false}, bleEncrypted{false};
static std::atomic<uint16_t> bleHandle{BLE_HS_CONN_HANDLE_NONE}, bleMtu{23};
static std::atomic<uint32_t> bleEpoch{0}, bleDropped{0}, bleSent{0};
static char deviceBootId[17] = {};
static CommandFramer bleRx;

static bool bleEnqueue(const char* line, bool priority = false) {
  if (!bleQueue || !bleSubscribed.load() || !bleEncrypted.load()) return false;
  const size_t length = strnlen(line, BLE_FRAME_CAPACITY);
  if (length == 0 || length >= BLE_FRAME_CAPACITY) {
    ++bleDropped;
    return false;
  }
  BleFrame frame{};
  frame.epoch = bleEpoch.load();
  frame.length = length;
  memcpy(frame.bytes, line, length);
  // Control replies have priority; a full queue drops a frame rather than waiting
  // in a BLE callback or the sensor loop. Sequence counters expose missing status.
  const BaseType_t result = priority ? xQueueSendToFront(bleQueue, &frame, 0)
                                    : xQueueSend(bleQueue, &frame, 0);
  if (result != pdTRUE) ++bleDropped;
  return result == pdTRUE;
}

static void bleTransmitTask(void*) {
  BleFrame frame{};
  for (;;) {
    if (xQueueReceive(bleQueue, &frame, portMAX_DELAY) != pdTRUE) continue;
    bool complete = true;
    for (size_t offset = 0; offset < frame.length;) {
      if (!bleSubscribed.load() || !bleEncrypted.load() || frame.epoch != bleEpoch.load()) {
        complete = false;
        break;
      }
      const uint16_t mtu = bleMtu.load();
      const size_t payload = mtu > 3 ? min(size_t(mtu - 3), size_t(180)) : 20;
      const size_t length = min(payload, size_t(frame.length - offset));
      bool notified = false;
      for (unsigned attempt = 0; attempt < 3 && bleSubscribed.load() && frame.epoch == bleEpoch.load(); ++attempt) {
        if (bleTx->notify(reinterpret_cast<const uint8_t*>(frame.bytes + offset), length, bleHandle.load())) {
          notified = true;
          break;
        }
        vTaskDelay(pdMS_TO_TICKS(8));
      }
      if (!notified) {
        // Flush a failed partial JSON frame. The client must ignore malformed
        // lines and reset its buffer on every reconnect.
        if (bleSubscribed.load() && frame.epoch == bleEpoch.load()) {
          const uint8_t newline = '\n';
          bleTx->notify(&newline, 1, bleHandle.load());
        }
        complete = false;
        break;
      }
      offset += length;
      vTaskDelay(pdMS_TO_TICKS(4));
    }
    if (complete) ++bleSent;
    else ++bleDropped;
  }
}

class MersadServerCallbacks : public NimBLEServerCallbacks {
  void onConnect(NimBLEServer* server, NimBLEConnInfo& info) override {
    ++bleEpoch;
    bleConnected = true;
    bleSubscribed = false;
    bleEncrypted = false;
    bleRx.reset();
    bleHandle = info.getConnHandle();
    bleMtu = 23;
    server->updateConnParams(info.getConnHandle(), 24, 48, 0, 400);
    NimBLEDevice::startSecurity(info.getConnHandle());
    Serial.printf("{\"event\":\"ble_connected\",\"handle\":%u}\n", info.getConnHandle());
  }
  void onDisconnect(NimBLEServer*, NimBLEConnInfo&, int reason) override {
    bleSubscribed = false;
    bleConnected = false;
    bleEncrypted = false;
    bleRx.reset();
    ++bleEpoch;
    bleHandle = BLE_HS_CONN_HANDLE_NONE;
    if (bleQueue) xQueueReset(bleQueue);
    NimBLEDevice::startAdvertising();
    Serial.printf("{\"event\":\"ble_disconnected\",\"reason\":%d}\n", reason);
  }
  void onMTUChange(uint16_t mtu, NimBLEConnInfo&) override { bleMtu = mtu; }
  void onAuthenticationComplete(NimBLEConnInfo& info) override {
    bleEncrypted = info.isEncrypted();
    Serial.printf("{\"event\":\"ble_security\",\"encrypted\":%s,\"bonded\":%s}\n", info.isEncrypted() ? "true" : "false", info.isBonded() ? "true" : "false");
    if (!info.isEncrypted()) NimBLEDevice::getServer()->disconnect(info.getConnHandle());
  }
};

class MersadTxCallbacks : public NimBLECharacteristicCallbacks {
  void onRead(NimBLECharacteristic* characteristic, NimBLEConnInfo&) override {
    char hello[160];
    snprintf(hello, sizeof(hello), "{\"event\":\"hello\",\"protocol\":1,\"boot_id\":\"%s\",\"ms\":%lu}\n", deviceBootId, static_cast<unsigned long>(millis()));
    characteristic->setValue(hello);
  }
  void onSubscribe(NimBLECharacteristic*, NimBLEConnInfo&, uint16_t subscription) override {
    bleSubscribed = (subscription & 1) != 0;
    if (!bleSubscribed.load()) {
      ++bleEpoch;
      if (bleQueue) xQueueReset(bleQueue);
    }
    Serial.printf("{\"event\":\"ble_subscription\",\"notifications\":%s}\n", bleSubscribed.load() ? "true" : "false");
  }
};

class MersadRxCallbacks : public NimBLECharacteristicCallbacks {
  void command(const std::string& input) {
    char nonce[41] = {};
    if (!clockNonce(input, nonce, sizeof(nonce))) return;
    char reply[180];
    snprintf(reply, sizeof(reply), "{\"event\":\"clock\",\"nonce\":\"%s\",\"ms\":%lu,\"boot_id\":\"%s\"}\n",
             nonce, static_cast<unsigned long>(millis()), deviceBootId);
    bleEnqueue(reply, true);
  }
  void onWrite(NimBLECharacteristic* characteristic, NimBLEConnInfo& info) override {
    if (!info.isEncrypted()) return;
    const std::string fragment = characteristic->getValue();
    bleRx.feed(fragment, [this](const std::string& line) { command(line); });
  }
};

static void startBle() {
  snprintf(deviceBootId, sizeof(deviceBootId), "%08lx%08lx", static_cast<unsigned long>(esp_random()), static_cast<unsigned long>(esp_random()));
  bleQueue = xQueueCreate(3, sizeof(BleFrame));
  if (!bleQueue) {
    Serial.println("{\"event\":\"ble_init\",\"ok\":false,\"reason\":\"queue_allocation\"}");
    return;
  }
  NimBLEDevice::init("MERSAD-ESP32");
  NimBLEDevice::setSecurityIOCap(BLE_HS_IO_NO_INPUT_OUTPUT);
  NimBLEDevice::setSecurityAuth(true, false, true); // Bonding + encryption, Just Works (no MITM claim).
  NimBLEDevice::setMTU(185);
  NimBLEServer* server = NimBLEDevice::createServer();
  server->setCallbacks(new MersadServerCallbacks());
  NimBLEService* service = server->createService(BLE_SERVICE_UUID);
  bleTx = service->createCharacteristic(BLE_TX_UUID, NIMBLE_PROPERTY::READ | NIMBLE_PROPERTY::READ_ENC | NIMBLE_PROPERTY::NOTIFY, 512);
  bleTx->setCallbacks(new MersadTxCallbacks());
  NimBLECharacteristic* rx = service->createCharacteristic(BLE_RX_UUID, NIMBLE_PROPERTY::WRITE | NIMBLE_PROPERTY::WRITE_NR | NIMBLE_PROPERTY::WRITE_ENC, 256);
  rx->setCallbacks(new MersadRxCallbacks());
  service->start();
  NimBLEAdvertising* advertising = NimBLEDevice::getAdvertising();
  advertising->enableScanResponse(true);
  advertising->setName("MERSAD-ESP32");
  advertising->addServiceUUID(BLE_SERVICE_UUID);
  const bool started = advertising->start();
  const BaseType_t task = xTaskCreatePinnedToCore(bleTransmitTask, "mersad_ble_tx", 4096, nullptr, 1, nullptr, 0);
  Serial.printf("{\"event\":\"ble_init\",\"ok\":%s,\"name\":\"MERSAD-ESP32\",\"service\":\"%s\",\"boot_id\":\"%s\"}\n",
                started && task == pdPASS ? "true" : "false", BLE_SERVICE_UUID, deviceBootId);
}
