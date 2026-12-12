"""Nine isolated tests of the real MERSAD classify() using simulated data."""
from datetime import datetime, timedelta, timezone

import analysis
from models import Sample, MotionWindow

NOW = datetime(2026, 12, 12, 12, 0, tzinfo=timezone.utc)
ROUTE = [(21.50, 39.20), (21.51, 39.20)]
LIMIT = 60


def window(forward=0, braking=0, forward_ms=0, braking_ms=0):
    return MotionWindow(
        start_ms=0, end_ms=1000, sample_count=50,
        peak_mps2=max(forward, braking), gyro_peak_radps=0.1,
        over_threshold_ms=max(forward_ms, braking_ms), rms_mps2=0.5 if max(forward, braking) >= 0.5 else 0,
        forward_peak_mps2=forward, braking_peak_mps2=braking,
        forward_duration_ms=forward_ms, braking_duration_ms=braking_ms,
        forward_axis_verified=True,
    )


def sample(**changes):
    data = dict(captured_at=NOW, device_ms=5000, source='ble',
                boot_id='ride-1', fix_ok=True, latitude=21.505,
                longitude=39.20, speed_mps=10, horizontal_accuracy_m=5,
                position_source='external_gps', position_captured_at=NOW)
    data.update(changes)
    return Sample(**data)


def previous(speed=10, interval=1):
    return dict(fix_ok=True, speed_mps=speed, horizontal_accuracy_m=5,
                position_source='external_gps', boot_id='ride-1',
                position_captured_at=(NOW-timedelta(seconds=interval)).isoformat())


def check_events(events, *expected):
    assert sorted(name for name, _ in events) == sorted(expected)
    return dict(events)


# TC1: Normal IMU data takes priority over a sharp GPS speed change.
def test_tc1_normal_driving():
    current = sample(motion_window=window(forward=1, braking=1))
    events = analysis.classify(current, previous(speed=15), ROUTE, LIMIT)
    check_events(events)


# TC2: IMU harsh braking, speeding and route deviation together.
def test_tc2_braking_speeding_deviation():
    current = sample(speed_mps=25, longitude=39.205,
                     motion_window=window(braking=5, braking_ms=400))
    events = analysis.classify(current, previous(speed=25), ROUTE, LIMIT)
    details = check_events(events, 'Harsh Braking', 'Speeding', 'Route Deviation')
    assert details['Harsh Braking']['source'] == 'imu_directional_window'
    assert details['Harsh Braking']['peak_mps2'] == 5
    assert details['Speeding']['speed_kph'] == 90
    assert details['Route Deviation']['distance_from_route_m'] > 100


# TC3: Sustained IMU acceleration.
def test_tc3_sudden_acceleration_imu():
    current = sample(motion_window=window(forward=4, forward_ms=400))
    events = analysis.classify(current, previous(), ROUTE, LIMIT)
    details = check_events(events, 'Sudden Acceleration')
    assert details['Sudden Acceleration']['source'] == 'imu_directional_window'
    assert details['Sudden Acceleration']['peak_mps2'] == 4


# TC4: Peaks exceed thresholds, but neither duration is sufficient.
def test_tc4_insufficient_imu_duration():
    current = sample(motion_window=window(forward=4, braking=5,
                                         forward_ms=50, braking_ms=50))
    events = analysis.classify(current, previous(), ROUTE, LIMIT)
    check_events(events)


# TC5: GPS fallback detects braking when IMU window is absent.
def test_tc5_gps_braking():
    events = analysis.classify(sample(speed_mps=5), previous(speed=10), ROUTE, LIMIT)
    details = check_events(events, 'Harsh Braking')
    assert details['Harsh Braking']['source'] == 'external_gps'
    assert details['Harsh Braking']['acceleration_mps2'] == -5


# TC6: GPS fallback detects acceleration when IMU window is absent.
def test_tc6_gps_acceleration():
    events = analysis.classify(sample(speed_mps=15), previous(speed=10), ROUTE, LIMIT)
    details = check_events(events, 'Sudden Acceleration')
    assert details['Sudden Acceleration']['source'] == 'external_gps'
    assert details['Sudden Acceleration']['acceleration_mps2'] == 5


# TC7: Normal GPS speed change; no planned route or configured limit.
def test_tc7_normal_gps_speed():
    events = analysis.classify(sample(speed_mps=11), previous(speed=10), [], None)
    check_events(events)


# TC8: Unusable current GPS (accuracy exceeds 25 m), no IMU window.
def test_tc8_invalid_gps():
    current = sample(speed_mps=25, longitude=39.205, horizontal_accuracy_m=50)
    events = analysis.classify(current, previous(speed=10), ROUTE, LIMIT)
    check_events(events)


# TC9: GPS measurement interval exceeds the permitted 0.5–3 s.
def test_tc9_invalid_gps_interval():
    events = analysis.classify(sample(speed_mps=1), previous(speed=15, interval=4), ROUTE, LIMIT)
    check_events(events)