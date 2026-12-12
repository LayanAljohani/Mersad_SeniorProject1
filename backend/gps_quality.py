"""Non-invasive GPS quality helpers for future integration.
No changed detection decisions until GPS accuracy data has been validated.
"""
import math

def gps_quality_ok(*, fix_ok, latitude, longitude, horizontal_accuracy_m, max_accuracy_m=25.0):
    if fix_ok is not True:
        return False
    try:
        lat, lon, acc = float(latitude), float(longitude), float(horizontal_accuracy_m)
    except (ValueError, TypeError, OverflowError):
        return False
    return (all(math.isfinite(v) for v in (lat,lon,acc)) and
            -90 <= lat <= 90 and -180 <= lon <= 180 and
            0 <= acc <= max_accuracy_m)
