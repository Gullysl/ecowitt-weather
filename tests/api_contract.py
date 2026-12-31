"""Checks that every API response has the fields the iOS app's Swift models decode.

Usage: WEATHER_URL=https://your-server WEATHER_TOKEN=... python3 tests/api_contract.py
"""

import json
import os
import sys
import urllib.error
import urllib.request

BASE = os.environ.get("WEATHER_URL", "https://weather.example.com")
TOKEN = os.environ.get("WEATHER_TOKEN", "")

# (path, required top-level keys, {list key: required item keys})
CONTRACTS = [
    ("/api/current", ["ts", "temp_out_f", "hum_out", "feels_f", "dew_f", "temp_in_f", "hum_in", "pressure_inhg",
                      "wind_mph", "gust_mph", "wind_dir", "solar_wm2", "uvi", "rain_rate", "rain_daily",
                      "battery_console", "battery_array", "qnh_factor"], {}),
    ("/api/history?range=1d", ["range", "bucket_seconds", "points"], {"points": ["t"]}),
    ("/api/forecast", ["issued", "hours", "days"], {
        "hours": ["target_ts", "hours_ahead", "condition", "temp", "humidity", "pressure", "precip_prob",
                  "precip_amt", "wind", "bearing", "raw_temp", "correction"],
        "days": ["date_ord", "condition", "tmax", "tmin", "precip_prob", "precip_amt", "wind"],
    }),
    ("/api/forecast/explain", ["issued", "inputs", "learning", "hours", "accuracy", "method"], {
        "hours": ["target_ts", "hours_ahead", "condition", "temp", "raw_temp", "correction", "precip_prob", "wind"],
    }),
    ("/api/forecast/accuracy", ["temperature", "wind", "humidity", "pressure", "rain", "rain_amount",
                                "daily", "rain_calibration", "benchmark_provider"], {}),
    ("/api/stats", ["ts", "battery_console", "battery_array", "solar_now", "uvi_now", "solar_peak_24h",
                    "solar_avg_24h", "battery_min_24h", "battery_avg_24h", "battery_max_24h",
                    "array_low_readings_24h", "array_samples_24h", "readings_24h", "readings", "first_ts"], {}),
    ("/api/verify?hours=24", ["hours", "points"], {"points": ["t", "lead_hours", "forecast_c", "measured_c",
                                                               "wind_forecast_ms", "wind_measured_ms",
                                                               "pressure_forecast_hpa", "pressure_measured_hpa"]}),
    ("/api/daily?days=30", ["days"], {"days": ["date", "readings", "complete"]}),
    ("/api/records?range=all", ["range", "from", "to", "records"], {}),
    ("/api/status", ["ts", "readings_total", "database_bytes", "disk_free_bytes", "disk_total_bytes", "load_1m",
                     "qnh_factor"], {}),
    ("/api/app/manifest", ["version", "build", "ipa_url"], {}),
]


def get(path, token=TOKEN):
    req = urllib.request.Request(BASE + path, headers={"User-Agent": "EcowittWeatherTests/1.0"})
    if token:
        req.add_header("X-Token", token)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, json.loads(r.read() or b"null")
    except urllib.error.HTTPError as e:
        return e.code, None


def main():
    failures = []
    for path, keys, lists in CONTRACTS:
        status, body = get(path)
        if status != 200 or not isinstance(body, dict):
            failures.append(f"{path}: HTTP {status}")
            continue
        missing = [k for k in keys if k not in body]
        if missing:
            failures.append(f"{path}: missing {missing}")
        for list_key, item_keys in lists.items():
            items = body.get(list_key) or []
            if not items:
                print(f"note  {path}: '{list_key}' is empty")
                continue
            for item in items[:3]:
                gone = [k for k in item_keys if k not in item]
                if gone:
                    failures.append(f"{path}: {list_key} item missing {gone}")
                    break
        print(f"ok    {path}" if not missing else f"FAIL  {path}")

    status, _ = get("/api/current", token="wrong")
    print(("ok    " if status == 401 else "FAIL  ") + "bad token is rejected (401)")
    if status != 401:
        failures.append("bad token not rejected")

    status, _ = get("/api/health", token="")
    print(("ok    " if status == 200 else "FAIL  ") + "public /api/health answers without a token")

    print()
    if failures:
        print("FAILURES:")
        for f in failures:
            print(" -", f)
        sys.exit(1)
    print("All contracts pass.")


if __name__ == "__main__":
    main()
