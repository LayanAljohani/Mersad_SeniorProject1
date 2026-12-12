import json
import math
import os
from urllib.request import urlopen
from urllib.error import URLError

OSRM_URL = os.environ.get(
    "MERSAD_ROUTING_URL",
    "https://router.project-osrm.org"
).rstrip("/")


def valid_coordinates(lat, lon):
    return (
        math.isfinite(lat)
        and math.isfinite(lon)
        and -90 <= lat <= 90
        and -180 <= lon <= 180
    )


def calculate_route(start_lat, start_lon,
                    destination_lat, destination_lon):

    if not valid_coordinates(start_lat, start_lon):
        raise ValueError("Invalid starting location")

    if not valid_coordinates(destination_lat, destination_lon):
        raise ValueError("Invalid destination location")

    coordinates = (
        f"{start_lon},{start_lat};"
        f"{destination_lon},{destination_lat}"
    )

    url = (
        f"{OSRM_URL}/route/v1/driving/{coordinates}"
        "?overview=full&geometries=geojson"
        "&steps=false&alternatives=false"
    )

    try:
        with urlopen(url, timeout=15) as response:
            data = json.load(response)

    except (URLError, TimeoutError, ValueError) as error:
        raise RuntimeError(
            "Routing service unavailable"
        ) from error

    if data.get("code") != "Ok" or not data.get("routes"):
        raise RuntimeError("No route found")

    route = data["routes"][0]

    planned_route = [
        [lat, lon]
        for lon, lat in route["geometry"]["coordinates"]
    ]

    return {
        "planned_route": planned_route,
        "estimated_distance_m": route["distance"],
        "estimated_duration_s": route["duration"],
        "routing_provider": "OSRM",
        "routing_profile": "driving"
    }