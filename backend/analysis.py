"""Transparent prototype rules; thresholds require validation on real rides."""
import math
import os

def distance_m(a, b):
    lat1, lon1, lat2, lon2 = map(math.radians, (*a, *b))
    h = math.sin((lat2-lat1)/2)**2 + math.cos(lat1)*math.cos(lat2)*math.sin((lon2-lon1)/2)**2
    return 6371000 * 2 * math.asin(min(1, math.sqrt(h)))

def route_distance(point, route):
    if len(route) < 2:
        return None
    scale = math.cos(math.radians(point[0]))
    def xy(p):
        return ((p[1]-point[1])*111320*scale,(p[0]-point[0])*111320)
    best = float('inf')
    for a,b in zip(route,route[1:]):
        ax,ay=xy(a); bx,by=xy(b);dx=bx-ax;dy=by-ay
        t=max(0,min(1,-(ax*dx+ay*dy)/(dx*dx+dy*dy))) if dx*dx+dy*dy else 0
        best=min(best,math.hypot(ax+t*dx,ay+t*dy))
    return best

# Experimental only. Firmware threshold constants must match those below.
# Keep explicit profiles; production defaults to baseline unless explicitly selected.
IMU_PROFILE = os.getenv('MERSAD_IMU_PROFILE', 'baseline')
if IMU_PROFILE not in ('baseline', 'dataset2_trial'):
    raise ValueError('MERSAD_IMU_PROFILE must be baseline or dataset2_trial')
IMU_FORWARD_THRESHOLD_MPS2 = 3.0
IMU_BRAKING_THRESHOLD_MPS2 = 4.0 if IMU_PROFILE == 'baseline' else 3.0
IMU_ACCEL_DURATION_MS = 300 if IMU_PROFILE == 'baseline' else 200
IMU_BRAKE_DURATION_MS = 300 if IMU_PROFILE == 'baseline' else 100
IMU_MIN_DURATION_MS = min(IMU_ACCEL_DURATION_MS, IMU_BRAKE_DURATION_MS)
IMU_MIN_SAMPLES_PER_WINDOW = 20
# A confirmed continuous run can span two 1-second buckets. In that case,
# the bucket that first reaches 300ms may contain fewer than 20 fresh samples.
# Require >=8 fresh samples and a full sustained duration for that exception.
IMU_MIN_SAMPLES_WITH_CONTINUATION = 8

def _window_values(window):
    if window is None:
        return None
    if hasattr(window, 'model_dump'):
        window = window.model_dump()
    if not isinstance(window, dict) or window.get('forward_axis_verified') is not True:
        return None
    keys = ('forward_peak_mps2','braking_peak_mps2','forward_duration_ms','braking_duration_ms')
    if any(window.get(k) is None for k in keys):
        return None
    try:
        start, end = int(window['start_ms']), int(window['end_ms'])
        duration = (end-start) & 0xffffffff
        n = int(window['sample_count'])
        fpeak, bpeak = float(window['forward_peak_mps2']),float(window['braking_peak_mps2'])
        fd, bd = int(window['forward_duration_ms']),int(window['braking_duration_ms'])
    except (KeyError,TypeError,ValueError,OverflowError):
        return None
    if not 1 <= duration <= 2000 or n < IMU_MIN_SAMPLES_WITH_CONTINUATION:
        return None
    if any(not math.isfinite(v) or v < 0 for v in (fpeak,bpeak)):
        return None
    if not 0 <= fd <= duration or not 0 <= bd <= duration:
        return None
    # Sparse buckets with insufficient fresh samples are accepted only when
    # the device already measured a sustained directional event.
    if n < IMU_MIN_SAMPLES_PER_WINDOW and max(fd,bd) < IMU_MIN_DURATION_MS:
        return None
    return (start,end,n,fpeak,bpeak,fd,bd)

def classify(sample, previous, planned_route, speed_limit_kph=None):
    events=[]
    imu = _window_values(getattr(sample,'motion_window',None))
    if imu is not None:
        start,end,n,fpeak,bpeak,fd,bd = imu
        # The same IMU evidence is not reclassified using GPS on this sample.
        # Historical GPS-based behavior remains as fallback when IMU evidence
        # is absent/unverified, preserving backward compatibility.
        if bd >= IMU_BRAKE_DURATION_MS and bpeak >= IMU_BRAKING_THRESHOLD_MPS2:
            events.append(('Harsh Braking',{
                'source':'imu_directional_window', 'peak_mps2':round(bpeak,2),
                'duration_ms':bd,'window_start_ms':start,'window_end_ms':end,
                'sample_count':n,'threshold_mps2':IMU_BRAKING_THRESHOLD_MPS2,
                'min_duration_ms':IMU_BRAKE_DURATION_MS}))
        if fd >= IMU_ACCEL_DURATION_MS and fpeak >= IMU_FORWARD_THRESHOLD_MPS2:
            events.append(('Sudden Acceleration',{
                'source':'imu_directional_window', 'peak_mps2':round(fpeak,2),
                'duration_ms':fd,'window_start_ms':start,'window_end_ms':end,
                'sample_count':n,'threshold_mps2':IMU_FORWARD_THRESHOLD_MPS2,
                'min_duration_ms':IMU_ACCEL_DURATION_MS}))
    usable = sample.fix_ok and sample.horizontal_accuracy_m is not None and sample.horizontal_accuracy_m <= 25
    if usable and sample.speed_mps is not None:
        if imu is None and previous and previous['fix_ok'] and previous['speed_mps'] is not None and previous['horizontal_accuracy_m'] is not None and previous['horizontal_accuracy_m']<=25 and previous.get('position_source')==sample.position_source and previous.get('boot_id')==sample.boot_id:
            from datetime import datetime
            dt=(sample.position_captured_at-datetime.fromisoformat(previous['position_captured_at'])).total_seconds() if sample.position_captured_at is not None and previous.get('position_captured_at') else 0
            if 0.5 <= dt <= 3:
                acceleration=(sample.speed_mps-previous['speed_mps'])/dt
                if abs(acceleration)>=3:
                    events.append(('Harsh Braking' if acceleration<0 else 'Sudden Acceleration',{'acceleration_mps2':round(acceleration,2),'source':sample.position_source,'threshold_mps2':3,'measurement_interval_s':dt}))
        if speed_limit_kph is not None and sample.speed_mps*3.6>speed_limit_kph+3:
            events.append(('Speeding',{'speed_kph':round(sample.speed_mps*3.6,1),'configured_limit_kph':speed_limit_kph,'tolerance_kph':3,'source':sample.position_source}))
    if usable and sample.latitude is not None and sample.longitude is not None:
        deviation=route_distance((sample.latitude,sample.longitude),planned_route)
        if deviation is not None and deviation>100:
            events.append(('Route Deviation',{'distance_from_route_m':round(deviation,1),'threshold_m':100}))
    # Directional IMU windows are used only after axis verification; GPS fallback otherwise.
    return events
