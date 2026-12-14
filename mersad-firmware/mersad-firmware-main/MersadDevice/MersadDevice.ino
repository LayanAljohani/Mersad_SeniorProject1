// MERSAD device: ESP-WROOM-32, NEO-M9N over I2C, BNO085 over SPI.
// USB + Nordic-UART BLE telemetry. No permanent GNSS configuration writes.
#include <Wire.h>
#include <SPI.h>
#include <Adafruit_BNO08x.h>
#include <SparkFun_u-blox_GNSS_Arduino_Library.h>
#include "BleTransport.h"
#include "MotionWindow.h"
#include "TimedBno08x.h"
#include <esp_timer.h>

constexpr int GPS_SDA = 21, GPS_SCL = 22;
constexpr int IMU_SCK = 18, IMU_MISO = 19, IMU_MOSI = 23;
constexpr int IMU_CS = 27, IMU_INT = 32, IMU_RST = 33;
// BNO085 P0 and P1 must both be HIGH at reset to select SPI.
TimedBno08x imu(IMU_RST, IMU_INT);
class DiagnosticGnss : public SFE_UBLOX_GNSS {
public:
  int readConfig(uint32_t key) {
    uint8_t payload[16] = {};
    for (unsigned i = 0; i < 4; ++i) payload[4+i] = key >> (8*i);
    ubxPacket packet = {UBX_CLASS_CFG, UBX_CFG_VALGET, 8, 0, 0, payload, 0, 0,
      SFE_UBLOX_PACKET_VALIDITY_NOT_DEFINED, SFE_UBLOX_PACKET_VALIDITY_NOT_DEFINED};
    if (sendCommand(&packet, 500) != SFE_UBLOX_STATUS_DATA_RECEIVED || packet.len < 9) return -1;
    return ((key >> 28) == 3 && packet.len >= 10) ? (payload[8] | (payload[9] << 8)) : payload[8];
  }
  void printModuleInfo() {
    uint8_t payload[512] = {};
    ubxPacket packet = {0, 0, 0, 0, 0, payload, 0, 0,
      SFE_UBLOX_PACKET_VALIDITY_NOT_DEFINED, SFE_UBLOX_PACKET_VALIDITY_NOT_DEFINED};
    packet.cls = UBX_CLASS_MON;
    packet.id = UBX_MON_VER;
    if (sendCommand(&packet, 1000) != SFE_UBLOX_STATUS_DATA_RECEIVED) {
      Serial.println("{\"event\":\"gps_module_info\",\"ok\":false}");
      return;
    }
    uint16_t start = 0;
    while (start < packet.len && start < sizeof(payload)) {
      uint16_t width = start == 30 ? 10 : 30;
      char field[31] = {};
      for (uint16_t j = 0; j < width && start+j < packet.len && start+j < sizeof(payload); ++j) {
        uint8_t c = payload[start+j];
        if (c == 0) break;
        field[j] = (c >= 32 && c < 127 && c != '"' && c != '\\') ? c : '?';
      }
      Serial.printf("{\"event\":\"gps_module_info\",\"offset\":%u,\"text\":\"%s\"}\n",start,field);
      start += width;
    }
  }
};
DiagnosticGnss gps;
sh2_SensorValue_t sample;
bool gpsReady = false, imuReady = false;
bool haveAccel = false, haveGyro = false, havePvt = false, haveLinear = false;
float lx=0, ly=0, lz=0;
uint32_t lastLinear=0;
int32_t latitudeE7=0, longitudeE7=0;
uint32_t horizontalAccuracyMm=0, speedAccuracyMmps=0;
bool gpsUtcValid=false;
char gpsUtc[28]={};
float gpsTimeAccuracyMs=-1;
uint32_t statusSequence=0;
MotionWindows motionWindows;
float ax = 0, ay = 0, az = 0, gx = 0, gy = 0, gz = 0;
uint32_t accelCount = 0, gyroCount = 0, lastAccel = 0, lastGyro = 0;
uint32_t lastGps = 0, lastPrint = 0, lastGpsPoll = 0;
uint32_t lastGpsDiagnostics = 0;
uint8_t fixType = 0, satellites = 0;
bool fixOk = false;
int32_t speedMmps = 0;

void printGpsSettings() {
  gps.printModuleInfo();
  struct Setting { const char *name; uint32_t key; };
  const Setting settings[] = {
    {"gps_enabled", UBLOX_CFG_SIGNAL_GPS_ENA},
    {"gps_l1_enabled", UBLOX_CFG_SIGNAL_GPS_L1CA_ENA},
    {"galileo_enabled", UBLOX_CFG_SIGNAL_GAL_ENA},
    {"galileo_e1_enabled", UBLOX_CFG_SIGNAL_GAL_E1_ENA},
    {"beidou_enabled", UBLOX_CFG_SIGNAL_BDS_ENA},
    {"glonass_enabled", UBLOX_CFG_SIGNAL_GLO_ENA},
    {"glonass_l1_enabled", UBLOX_CFG_SIGNAL_GLO_L1_ENA},
    {"measurement_ms", UBLOX_CFG_RATE_MEAS},
    {"fix_mode", UBLOX_CFG_NAVSPG_FIXMODE},
    {"minimum_satellites", UBLOX_CFG_NAVSPG_INFIL_MINSVS},
    {"minimum_cno", UBLOX_CFG_NAVSPG_INFIL_MINCNO},
    {"minimum_elevation", UBLOX_CFG_NAVSPG_INFIL_MINELEV},
    {"cno_required_satellites", UBLOX_CFG_NAVSPG_INFIL_NCNOTHRS},
    {"cno_threshold", UBLOX_CFG_NAVSPG_INFIL_CNOTHRS}
  };
  for (const auto &s : settings) {
    Serial.printf("{\"event\":\"gps_config\",\"name\":\"%s\",\"value\":%d}\n",s.name,gps.readConfig(s.key));
  }
}

void printGpsReception() {
  if (gps.getNAVSAT(500) && gps.packetUBXNAVSAT != nullptr) {
    const auto &sat = gps.packetUBXNAVSAT->data;
    unsigned signals = 0, acquired = 0, locked = 0, used = 0, strongest = 0;
    for (unsigned i = 0; i < sat.header.numSvs; ++i) {
      const auto &s = sat.blocks[i];
      if (s.cno > 0) ++signals;
      if (s.flags.bits.qualityInd >= 2) ++acquired;
      if (s.flags.bits.qualityInd >= 4) ++locked;
      if (s.flags.bits.svUsed) ++used;
      if (s.cno > strongest) strongest = s.cno;
    }
    Serial.printf("{\"event\":\"gps_reception\",\"listed_satellites\":%u,"
                  "\"signals\":%u,\"acquired\":%u,\"locked\":%u,\"used\":%u,\"strongest_cno_dbhz\":%u}\n",
                  sat.header.numSvs,signals,acquired,locked,used,strongest);
  } else {
    Serial.println("{\"event\":\"gps_reception\",\"ok\":false}");
  }
  UBX_MON_RF_data_t rf = {};
  if (gps.getRFinformation(&rf, 500)) {
    for (unsigned i = 0; i < rf.header.nBlocks && i < UBX_MON_RF_MAX_BLOCKS; ++i) {
      const auto &b = rf.blocks[i];
      Serial.printf("{\"event\":\"gps_rf\",\"block\":%u,\"jamming_state\":%u,"
                    "\"antenna_status\":%u,\"antenna_power\":%u,\"noise\":%u,\"agc\":%u,\"jam_indicator\":%u}\n",
                    b.blockId,b.flags.bits.jammingState,b.antStatus,b.antPower,b.noisePerMS,b.agcCnt,b.jamInd);
    }
  } else {
    Serial.println("{\"event\":\"gps_rf\",\"ok\":false}");
  }
}

void enableImuReports() {
  imu.enableReport(SH2_LINEAR_ACCELERATION, 20000);
  bool accel = imu.enableReport(SH2_ACCELEROMETER, 20000);
  bool gyro = imu.enableReport(SH2_GYROSCOPE_CALIBRATED, 20000);
  Serial.printf("{\"event\":\"imu_reports\",\"accel\":%s,\"gyro\":%s}\n",
                accel ? "true" : "false", gyro ? "true" : "false");
}

void setup() {
  Serial.begin(115200);
  delay(1000);
  Serial.println("MERSAD_DEVICE_V2_BLE");
  startBle();
  Serial.printf("{\"event\":\"boot\",\"chip\":\"%s\",\"gps_sda\":21,\"gps_scl\":22,"
                "\"imu_sck\":18,\"imu_miso\":19,\"imu_mosi\":23,"
                "\"imu_cs\":27,\"imu_int\":32,\"imu_rst\":33}\n",
                ESP.getChipModel());

  pinMode(IMU_CS, OUTPUT);
  digitalWrite(IMU_CS, HIGH);
  Wire.begin(GPS_SDA, GPS_SCL);
  Wire.setClock(100000);
  Wire.setTimeOut(50);
  Wire.beginTransmission(0x42);
  uint8_t ack = Wire.endTransmission();
  Serial.printf("{\"event\":\"gps_i2c_probe\",\"address\":\"0x42\",\"error\":%u}\n", ack);
  gps.setPacketCfgPayloadSize(4096);
  if (ack == 0) gpsReady = gps.begin(Wire, 0x42, 1000);
  Serial.printf("{\"event\":\"gps_init\",\"ok\":%s}\n", gpsReady ? "true" : "false");
  if (gpsReady) {
    // RAM-only setting: do not call saveConfiguration/saveConfigSelective.
    bool configured = gps.setI2COutput(COM_TYPE_UBX, 1000);
    Serial.printf("{\"event\":\"gps_ubx_output\",\"ok\":%s}\n", configured ? "true" : "false");
    printGpsSettings();
  }

  SPI.begin(IMU_SCK, IMU_MISO, IMU_MOSI, IMU_CS);
  Serial.printf("{\"event\":\"imu_init_start\",\"int_level\":%d}\n", digitalRead(IMU_INT));
  imuReady = imu.begin_SPI(IMU_CS, IMU_INT, &SPI);
  Serial.printf("{\"event\":\"imu_init\",\"ok\":%s,\"int_level\":%d}\n",
                imuReady ? "true" : "false", digitalRead(IMU_INT));
  if (imuReady) {
    for (uint8_t i = 0; i < imu.prodIds.numEntries; ++i) {
      Serial.printf("{\"event\":\"imu_product\",\"part\":%lu,\"major\":%u,\"minor\":%u}\n",
                    (unsigned long)imu.prodIds.entry[i].swPartNumber,
                    imu.prodIds.entry[i].swVersionMajor, imu.prodIds.entry[i].swVersionMinor);
    }
    enableImuReports();
  }
  Serial.println("{\"event\":\"setup_complete\"}");
}

void loop() {
  if (imuReady) {
    if (imu.wasReset()) {
      haveAccel = haveGyro = haveLinear = false;
      motionWindows.reset();
      Serial.println("{\"event\":\"imu_reset\"}");
      enableImuReports();
    }
    if (imu.getSensorEvent(&sample)) {
      if (sample.sensorId == SH2_ACCELEROMETER) {
        ax = sample.un.accelerometer.x;
        ay = sample.un.accelerometer.y;
        az = sample.un.accelerometer.z;
        lastAccel = millis();
        haveAccel = true;
        ++accelCount;
      } else if (sample.sensorId == SH2_LINEAR_ACCELERATION) {
        lx=sample.un.linearAcceleration.x; ly=sample.un.linearAcceleration.y; lz=sample.un.linearAcceleration.z;
        motionWindows.addLinear(sample.timestamp, lx, ly, lz);
        lastLinear=millis(); haveLinear=true;
      } else if (sample.sensorId == SH2_GYROSCOPE_CALIBRATED) {
        gx = sample.un.gyroscope.x;
        gy = sample.un.gyroscope.y;
        gz = sample.un.gyroscope.z;
        motionWindows.addGyro(sample.timestamp, gx, gy, gz);
        lastGyro = millis();
        haveGyro = true;
        ++gyroCount;
      }
    }
  }

  uint32_t now = millis();
  if (gpsReady && now - lastGpsPoll >= 1000) {
    lastGpsPoll = now;
    if (gps.getPVT(100)) {
      fixType = gps.getFixType();
      satellites = gps.getSIV();
      fixOk = gps.getGnssFixOk();
      speedMmps = gps.getGroundSpeed();
      latitudeE7=gps.getLatitude(); longitudeE7=gps.getLongitude(); horizontalAccuracyMm=gps.getHorizontalAccEst(); speedAccuracyMmps=gps.getSpeedAccEst();
      gpsUtcValid=gps.getDateValid() && gps.getTimeValid() && gps.getTimeFullyResolved();
      if (gpsUtcValid) {
        const uint16_t year=gps.getYear();
        const uint8_t month=gps.getMonth(), day=gps.getDay(), hour=gps.getHour(), minute=gps.getMinute(), second=gps.getSecond();
        gpsUtcValid=year>=2020 && year<=2100 && month>=1 && month<=12 && day>=1 && day<=31 && hour<=23 && minute<=59 && second<=59;
        if (gpsUtcValid) {
          snprintf(gpsUtc,sizeof(gpsUtc),"%04u-%02u-%02uT%02u:%02u:%02u.%03uZ",year,month,day,hour,minute,second,gps.getMillisecond());
          gpsTimeAccuracyMs=gps.packetUBXNAVPVT->data.tAcc/1000000.0f;
        }
      }
      havePvt = true;
      lastGps = millis();
    }
  }

  now = millis();
  if (Serial.available() && Serial.read()=='D' && gpsReady) printGpsReception();
  now = millis();
  if (now - lastPrint >= 1000) {
    lastPrint = now;
    bool usableFix=fixOk && havePvt && now-lastGps<=2500;
    char location[180];
    char gpsTime[150];
    if (gpsUtcValid && havePvt && now-lastGps<=2500) snprintf(gpsTime,sizeof(gpsTime),"\"gps_utc\":\"%s\",\"gps_time_valid\":true,\"gps_time_accuracy_ms\":%.3f",gpsUtc,gpsTimeAccuracyMs);
    else snprintf(gpsTime,sizeof(gpsTime),"\"gps_utc\":null,\"gps_time_valid\":false,\"gps_time_accuracy_ms\":-1");
    if (usableFix) snprintf(location,sizeof(location),"\"latitude\":%.7f,\"longitude\":%.7f,\"horizontal_accuracy_m\":%.3f",latitudeE7/1e7,longitudeE7/1e7,horizontalAccuracyMm/1000.0);
    else snprintf(location,sizeof(location),"\"latitude\":null,\"longitude\":null,\"horizontal_accuracy_m\":null");
    char frame[BLE_FRAME_CAPACITY];
    const MotionEvidence motion = motionWindows.take(esp_timer_get_time() / 1000ULL);
    int frameLength = snprintf(frame, sizeof(frame), "{\"event\":\"status\",\"ms\":%lu,\"gps_connected\":%s,"
                  "\"pvt_age_ms\":%ld,\"fix_type\":%u,\"fix_ok\":%s,\"satellites\":%u,"
                  "\"speed_mps\":%.3f,\"imu_connected\":%s,"
                  "\"accel_count\":%lu,\"gyro_count\":%lu,"
                  "\"accel_age_ms\":%ld,\"gyro_age_ms\":%ld,"
                  "\"accel_mps2\":[%.4f,%.4f,%.4f],\"gyro_radps\":[%.4f,%.4f,%.4f],\"linear_accel_mps2\":[%.4f,%.4f,%.4f],\"linear_age_ms\":%ld,%s,\"speed_accuracy_mps\":%.3f,\"seq\":%lu,\"boot_id\":\"%s\",\"ble_connected\":%s,\"ble_subscribed\":%s,\"ble_dropped\":%lu,"
                  "\"motion_window_start_ms\":%lu,\"motion_window_end_ms\":%lu,\"motion_sample_count\":%lu,\"motion_window_peak_mps2\":%.4f,\"gyro_window_peak_radps\":%.4f,\"motion_over_threshold_ms\":%lu,\"motion_window_rms_mps2\":%.4f,%s}\n",
                  (unsigned long)now, gpsReady ? "true" : "false",
                  havePvt ? (long)(now - lastGps) : -1L,
                  fixType, usableFix ? "true" : "false", satellites,
                  usableFix ? speedMmps / 1000.0f : -1.0f,
                  imuReady ? "true" : "false", (unsigned long)accelCount, (unsigned long)gyroCount,
                  haveAccel ? (long)(now - lastAccel) : -1L,
                  haveGyro ? (long)(now - lastGyro) : -1L,
                  ax, ay, az, gx, gy, gz, lx, ly, lz, haveLinear ? (long)(now-lastLinear) : -1L, location, usableFix ? speedAccuracyMmps / 1000.0f : -1.0f, (unsigned long)statusSequence++, deviceBootId, bleConnected.load() ? "true" : "false", bleSubscribed.load() ? "true" : "false", (unsigned long)bleDropped.load(),
                  (unsigned long)motion.startMs, (unsigned long)motion.endMs, (unsigned long)motion.samples, motion.peak, motion.gyroPeak, (unsigned long)motion.overThresholdMs, motion.rms, gpsTime);
    if (frameLength > 0 && frameLength < sizeof(frame)) {
      Serial.print(frame);
      bleEnqueue(frame);
    } else {
      Serial.println("{\"event\":\"frame_error\",\"reason\":\"oversize\"}");
    }
  }
  delay(1);
}
