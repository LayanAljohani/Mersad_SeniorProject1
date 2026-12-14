#pragma once
#include <cmath>
#include <cstdint>
#include <limits>

struct MotionEvidence {
  uint32_t startMs = 0, endMs = 0, samples = 0;
  float peak = 0, gyroPeak = 0, rms = 0;
  uint32_t overThresholdMs = 0;
};

// Three fixed sensor-time buckets tolerate the short FIFO backlog created by a
// GNSS poll. Samples use SH2 report timestamps, not the time the loop reads them.
class MotionWindows {
  struct Bucket {
    uint64_t second = std::numeric_limits<uint64_t>::max();
    uint32_t count = 0;
    float peak = 0, gyroPeak = 0;
    double sumSquares = 0;
    uint64_t lastLinearUs = 0;
    bool previousOver = false;
    uint32_t runUs = 0, maxRunUs = 0;
  } buckets[3];
  Bucket& forTime(uint64_t microseconds) {
    const uint64_t second = microseconds / 1000000ULL;
    Bucket& bucket = buckets[second % 3];
    if (bucket.second != second) { bucket = Bucket{}; bucket.second = second; }
    return bucket;
  }
public:
  void reset() { for (auto& bucket : buckets) bucket = Bucket{}; }
  void addLinear(uint64_t microseconds, float x, float y, float z) {
    if (!std::isfinite(x) || !std::isfinite(y) || !std::isfinite(z)) return;
    const float squared = x*x + y*y + z*z;
    if (!std::isfinite(squared)) return;
    const float norm = std::sqrt(squared);
    Bucket& b = forTime(microseconds);
    if (b.count && microseconds <= b.lastLinearUs) return;
    ++b.count;
    if (norm > b.peak) b.peak = norm;
    b.sumSquares += squared;
    const bool over = norm > 4.0f;
    const uint64_t elapsed = microseconds - b.lastLinearUs;
    if (b.previousOver && over && elapsed > 0 && elapsed <= 50000) {
      const uint64_t run = uint64_t(b.runUs) + elapsed;
      b.runUs = run > 1000000 ? 1000000 : static_cast<uint32_t>(run);
    } else b.runUs = 0;
    if (b.runUs > b.maxRunUs) b.maxRunUs = b.runUs;
    b.previousOver = over;
    b.lastLinearUs = microseconds;
  }
  void addGyro(uint64_t microseconds, float x, float y, float z) {
    if (!std::isfinite(x) || !std::isfinite(y) || !std::isfinite(z)) return;
    const float squared = x*x + y*y + z*z;
    if (!std::isfinite(squared)) return;
    Bucket& b = forTime(microseconds);
    const float norm = std::sqrt(squared);
    if (norm > b.gyroPeak) b.gyroPeak = norm;
  }
  MotionEvidence take(uint64_t uptimeMs) {
    MotionEvidence e{};
    // Delay a completed bucket by at least150ms for sensor-FIFO delivery.
    if (uptimeMs < 1150) return e;
    const uint64_t second = (uptimeMs - 150) / 1000 - 1;
    e.startMs = static_cast<uint32_t>(second * 1000);
    e.endMs = static_cast<uint32_t>((second + 1) * 1000);
    Bucket& b = buckets[second % 3];
    if (b.second == second) {
      e.samples = b.count; e.peak = b.peak; e.gyroPeak = b.gyroPeak;
      e.overThresholdMs = b.maxRunUs / 1000;
      e.rms = b.count ? std::sqrt(b.sumSquares / b.count) : 0;
      b = Bucket{}; // Each published bucket is drained once.
    }
    return e;
  }
};
