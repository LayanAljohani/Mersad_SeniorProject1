#include "../MersadDevice/MotionWindow.h"
#include <cassert>
#include <iostream>

int main() {
  MotionWindows windows;
  // The last instantaneous vector may be quiet; the window retains the transient.
  for (uint64_t t = 1000000; t < 2000000; t += 20000) {
    windows.addLinear(t, t <= 1200000 ? 5 : 0, 0, 0);
    windows.addGyro(t, 0, t == 1100000 ? 2 : 0, 0);
  }
  auto e = windows.take(2160);
  assert(e.startMs == 1000 && e.endMs == 2000 && e.samples == 50);
  assert(e.peak == 5 && e.gyroPeak == 2 && e.overThresholdMs == 200);
  assert(e.rms > 2 && e.rms < 3);
  assert(windows.take(2160).samples == 0);
  // A missing-report gap breaks the consecutive run.
  windows.addLinear(3000000, 6, 0, 0); windows.addLinear(3020000, 6, 0, 0);
  windows.addLinear(3100000, 6, 0, 0); windows.addLinear(3120000, 6, 0, 0);
  e = windows.take(4160);
  assert(e.overThresholdMs == 20);
  // Raw gravity is not passed here. Stationary gravity-removed acceleration is0.
  for (uint64_t t = 5000000; t < 6000000; t += 20000) windows.addLinear(t, 0, 0, 0);
  e = windows.take(6160);
  assert(e.peak == 0 && e.rms == 0 && e.overThresholdMs == 0 && e.samples == 50);
  // Sensor timestamp remains64bit, output uptime fields wrap safely.
  const uint64_t second = 4294967;
  windows.addLinear(second*1000000+10000, 5, 0, 0);
  windows.addLinear(second*1000000+30000, 5, 0, 0);
  e = windows.take((second+1)*1000+160);
  assert(static_cast<uint32_t>(e.endMs-e.startMs) == 1000 && e.samples == 2 && e.overThresholdMs == 20);
  windows.reset(); assert(windows.take((second+1)*1000+160).samples == 0);
  std::cout << "PASS: transient retention, RMS, consecutive duration, gap reset, gravity exclusion, drain, boot reset, uptime wrap\n";
}
