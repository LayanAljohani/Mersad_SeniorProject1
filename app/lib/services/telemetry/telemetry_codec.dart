import 'dart:convert';

class JsonLineFramer {
  final List<int> _bytes = [];
  bool _discard = false;
  int malformedFrames = 0;
  List<Map<String, dynamic>> add(List<int> chunk) {
    final result = <Map<String, dynamic>>[];
    for (final byte in chunk) {
      if (byte == 10) {
        if (!_discard && _bytes.isNotEmpty) {
          try {
            final value = jsonDecode(utf8.decode(_bytes));
            if (value is Map<String, dynamic>) {
              result.add(value);
            } else {
              malformedFrames++;
            }
          } catch (_) {
            malformedFrames++;
          }
        }
        _bytes.clear();
        _discard = false;
      } else if (!_discard) {
        _bytes.add(byte);
        if (_bytes.length > 4096) {
          _bytes.clear();
          _discard = true;
          malformedFrames++;
        }
      }
    }
    return result;
  }
}

class ClockMapper {
  String? bootId;
  int? offsetMs, lastRaw;
  int wraps = 0;
  double? uncertaintyMs;
  final Map<String, int> _pending = {};
  String request(DateTime sent) {
    final nonce = sent.microsecondsSinceEpoch.toString();
    _pending[nonce] = sent.millisecondsSinceEpoch;
    while (_pending.length > 8) {
      _pending.remove(_pending.keys.first);
    }
    return nonce;
  }

  int extended(int raw, String boot) {
    if (boot != bootId) {
      bootId = boot;
      offsetMs = null;
      uncertaintyMs = null;
      wraps = 0;
      lastRaw = null;
    }
    if (lastRaw != null && lastRaw! - raw > 0x80000000) wraps += 0x100000000;
    lastRaw = raw;
    return wraps + raw;
  }

  bool accept(Map<String, dynamic> r, DateTime received) {
    final sent = _pending.remove(r['nonce']);
    if (sent == null || r['ms'] is! num || r['boot_id'] is! String) {
      return false;
    }
    final end = received.millisecondsSinceEpoch, rtt = end - sent;
    if (rtt < 0 || rtt > 1500) return false;
    final ms = extended((r['ms'] as num).toInt(), r['boot_id']);
    offsetMs = ((sent + end) / 2).round() - ms;
    uncertaintyMs = rtt / 2;
    return true;
  }

  DateTime timestamp(int ms, String boot, DateTime received) {
    final value = extended(ms, boot);
    return offsetMs == null
        ? received
        : DateTime.fromMillisecondsSinceEpoch(value + offsetMs!, isUtc: true);
  }
}

Map<String, dynamic>? chooseGps(
    Map<String, dynamic>? external,
    Map<String, dynamic>? phone,
    DateTime sampleTime, {
      String? previousSource,
    }) {
  bool usable(Map<String, dynamic>? g) {
    if (g == null ||
        g['fix_ok'] != true ||
        g['latitude'] is! num ||
        g['longitude'] is! num ||
        g['horizontal_accuracy_m'] is! num) {
      return false;
    }
    final accuracy = (g['horizontal_accuracy_m'] as num).toDouble();
    final latitude = (g['latitude'] as num).toDouble(),
        longitude = (g['longitude'] as num).toDouble();
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180) {
      return false;
    }
    final t = DateTime.tryParse(g['captured_at']?.toString() ?? '');
    if (t == null || !accuracy.isFinite || accuracy < 0 || accuracy > 50) {
      return false;
    }
    final age = sampleTime.difference(t).inMilliseconds;
    return age >= -1000 && age <= 3000;
  }

  final candidates = <String, Map<String, dynamic>>{
    if (usable(external)) 'external_gps': external!,
    if (usable(phone)) 'phone_gps': phone!,
  };
  if (candidates.isEmpty) return null;
  final entries = candidates.entries.toList()
    ..sort(
          (a, b) => (a.value['horizontal_accuracy_m'] as num).compareTo(
        b.value['horizontal_accuracy_m'] as num,
      ),
    );
  var selected = entries.first;
  final previous = candidates[previousSource];
  if (previous != null &&
      selected.key != previousSource &&
      (selected.value['horizontal_accuracy_m'] as num) >=
          (previous['horizontal_accuracy_m'] as num) * .7) {
    selected = MapEntry(previousSource!, previous);
  }
  final speed = selected.value['speed_mps'];
  final speedAccuracy = selected.value['speed_accuracy_mps'];
  final speedValid =
      speed is num &&
          speed.isFinite &&
          speed >= 0 &&
          speed <= 150 &&
          (speedAccuracy == null ||
              (speedAccuracy is num &&
                  speedAccuracy.isFinite &&
                  speedAccuracy >= 0 &&
                  speedAccuracy <= 2));
  return {
    ...selected.value,
    'position_source': selected.key,
    'speed_mps': speedValid ? speed : null,
  };
}

Map<String, dynamic> externalGps(
    Map<String, dynamic> status,
    DateTime capture,
    ) {
  final age = (status['pvt_age_ms'] as num? ?? -1).toInt();
  final valid = status['fix_ok'] == true && age >= 0 && age <= 2500;
  final parsedUtc = status['gps_time_valid'] == true
      ? DateTime.tryParse(status['gps_utc']?.toString() ?? '')
      : null;
  final utc = parsedUtc != null && parsedUtc.isUtc ? parsedUtc : null;
  final accuracy = status['gps_time_accuracy_ms'];
  return {
    'captured_at':
    (utc ?? capture.subtract(Duration(milliseconds: age < 0 ? 0 : age)))
        .toUtc()
        .toIso8601String(),
    'time_source': utc == null ? 'receipt_age' : 'gps_utc',
    'time_accuracy_ms': accuracy is num && accuracy >= 0 ? accuracy : null,
    'fix_ok': valid,
    'latitude': valid ? status['latitude'] : null,
    'longitude': valid ? status['longitude'] : null,
    'horizontal_accuracy_m': valid ? status['horizontal_accuracy_m'] : null,
    'speed_mps': valid && (status['speed_mps'] as num? ?? -1) >= 0
        ? status['speed_mps']
        : null,
    'speed_accuracy_mps': valid ? status['speed_accuracy_mps'] : null,
  };
}
