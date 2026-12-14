#pragma once
#include <Adafruit_BNO08x.h>

static volatile uint32_t mersadImuInterruptUs = 0;
static volatile bool mersadImuHaveInterrupt = false;
// Keep the IRAM handler out of an inline class COMDAT section on classicESP32.
static void IRAM_ATTR mersadImuInterruptHandler() {
  mersadImuInterruptUs = micros();
  mersadImuHaveInterrupt = true;
}

// Adafruit_BNO08x1.2.7's SPI read callback leaves*t_us unset. SH2 needs
// the host interrupt timestamp to map report-time deltas into the host clock.
// Fix at the protected HAL boundary without editing the third-party library.
class TimedBno08x : public Adafruit_BNO08x {
  inline static int (*underlyingRead)(sh2_Hal_t*, uint8_t*, unsigned, uint32_t*) = nullptr;
  inline static uint8_t interruptPin = 32;
  static int timedRead(sh2_Hal_t* hal, uint8_t* buffer, unsigned length, uint32_t* timestampUs) {
    const uint32_t before = micros();
    const uint32_t firstInterrupt = mersadImuInterruptUs;
    const bool alreadyReady = digitalRead(interruptPin) == LOW && mersadImuHaveInterrupt && before-firstInterrupt <= 500000;
    const int result = underlyingRead(hal, buffer, length, timestampUs);
    if (result > 0) {
      const uint32_t after = micros();
      const uint32_t recentInterrupt = mersadImuInterruptUs;
      *timestampUs = alreadyReady ? firstInterrupt
                    : mersadImuHaveInterrupt && after-recentInterrupt <= 500000 ? recentInterrupt : after;
    }
    return result;
  }
protected:
  bool _init(int32_t sensorId) override {
    underlyingRead = _HAL.read;
    _HAL.read = timedRead;
    attachInterrupt(digitalPinToInterrupt(interruptPin), mersadImuInterruptHandler, FALLING);
    return Adafruit_BNO08x::_init(sensorId);
  }
public:
  TimedBno08x(int8_t resetPin, uint8_t irqPin) : Adafruit_BNO08x(resetPin) { interruptPin=irqPin; }
};
