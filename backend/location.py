"""Quality selection of independent GPS sources, never coordinate averaging."""
from models import GPSReading

MAX_AGE_SECONDS=3
MAX_FUTURE_SECONDS=1
MAX_POSITION_ACCURACY_METERS=50
SOURCE_SWITCH_RATIO=0.70

def usable(reading, at):
    if reading is None or not reading.fix_ok or reading.latitude is None or reading.longitude is None:
        return False
    age=(at-reading.captured_at).total_seconds()
    return (-MAX_FUTURE_SECONDS<=age<=MAX_AGE_SECONDS
            and reading.horizontal_accuracy_m is not None
            and reading.horizontal_accuracy_m<=MAX_POSITION_ACCURACY_METERS)

def select_location(sample, previous_source=None):
    """Update derived flat fields; keep both original GPS records untouched."""
    external=sample.external_gps
    phone=sample.phone_gps
    # Older USB records remain compatible and retain explicit measurement time.
    if external is None and phone is None:
        external=GPSReading(captured_at=sample.position_captured_at or sample.captured_at,
            fix_ok=sample.fix_ok,latitude=sample.latitude,longitude=sample.longitude,
            horizontal_accuracy_m=sample.horizontal_accuracy_m,speed_mps=sample.speed_mps,
            speed_accuracy_mps=sample.speed_accuracy_mps)
        sample.external_gps=external
    candidates={name:reading for name,reading in [('external_gps',external),('phone_gps',phone)] if usable(reading,sample.captured_at)}
    selected=None
    if candidates:
        best=min(candidates,key=lambda name:candidates[name].horizontal_accuracy_m)
        if previous_source in candidates:
            current=candidates[previous_source]
            selected=best if candidates[best].horizontal_accuracy_m<current.horizontal_accuracy_m*SOURCE_SWITCH_RATIO else previous_source
        else:selected=best
    sample.position_source=selected
    sample.fix_ok=selected is not None
    if selected is None:
        sample.latitude=sample.longitude=sample.speed_mps=sample.horizontal_accuracy_m=sample.speed_accuracy_mps=None
        sample.position_captured_at=None
    else:
        reading=candidates[selected]
        sample.latitude=reading.latitude;sample.longitude=reading.longitude
        sample.horizontal_accuracy_m=reading.horizontal_accuracy_m
        sample.position_captured_at=reading.captured_at
        sample.speed_accuracy_mps=reading.speed_accuracy_mps
        # Keep uncertain speed out of event calculations and the selected display.
        sample.speed_mps=reading.speed_mps if reading.speed_accuracy_mps is None or reading.speed_accuracy_mps<=2 else None
    return sample

# Tracking filters (prototype thresholds; validate with real rides).
# These affect the derived travelled path, not the original sensor records.
TRACK_MAX_ACCURACY_M = 25.0
TRACK_MAX_GAP_S = 5.0
TRACK_MAX_SPEED_MPS = 70.0
TRACK_STATIONARY_SPEED_MPS = 0.8
TRACK_MIN_MOVEMENT_M = 3.0


def _track_point(row):
    from datetime import datetime
    import math
    if row is None or not row['fix_ok']:
        return None
    lat, lon = row['latitude'], row['longitude']
    accuracy = row['horizontal_accuracy_m']
    timestamp = row['position_captured_at']
    if (lat is None or lon is None or accuracy is None or timestamp is None
            or not all(math.isfinite(v) for v in (lat, lon, accuracy))
            or not (-90 <= lat <= 90 and -180 <= lon <= 180)
            or not 0 <= accuracy <= TRACK_MAX_ACCURACY_M):
        return None
    if isinstance(timestamp, str):
        timestamp = datetime.fromisoformat(timestamp)
    if timestamp.tzinfo is None:
        return None
    return (lat, lon), timestamp, accuracy


def track_step(previous, current, anchor=None):
    """Return (action, distance_m) for derived tracking.

    previous: last raw sample; anchor: last accepted track point.
    Rows can be dictionaries or sqlite rows. Keep the anchor on 'skip';
    replace it on 'start', 'break', or 'move'. Start a new line segment
    on 'start' or 'break'; never add distance across a break.
    """
    from analysis import distance_m
    point = _track_point(current)
    if point is None:
        return 'skip', 0.0
    last = _track_point(previous)
    base = _track_point(anchor)
    if base is None:
        return 'start', 0.0
    if (last is None or current['position_source'] != previous['position_source']
            or current['position_source'] != anchor['position_source']):
        return 'break', 0.0
    dt = (point[1] - last[1]).total_seconds()
    if dt <= 0:
        return 'skip', 0.0
    if dt > TRACK_MAX_GAP_S:
        return 'break', 0.0
    elapsed = (point[1] - base[1]).total_seconds()
    if elapsed <= 0:
        return 'skip', 0.0
    step = distance_m(last[0], point[0])
    delta = distance_m(base[0], point[0])
    if (step / dt > TRACK_MAX_SPEED_MPS
            or delta / elapsed > TRACK_MAX_SPEED_MPS):
        return 'skip', 0.0
    speed, last_speed = current['speed_mps'], previous['speed_mps']
    if (speed is not None and last_speed is not None
            and 0 <= speed <= TRACK_STATIONARY_SPEED_MPS
            and 0 <= last_speed <= TRACK_STATIONARY_SPEED_MPS):
        return 'skip', 0.0
    noise_floor = max(TRACK_MIN_MOVEMENT_M,
                      min(12.0, max(point[2], base[2]) * 0.5))
    if delta < noise_floor:
        return 'skip', 0.0
    return 'move', delta
