import json
import sqlite3
import time
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

from logger import DB_PATH, ENV_PATH, init_db, load_env

HISTORY_URL = "https://api.ecowitt.net/api/v3/device/history"
CALL_BACK = "outdoor,indoor,pressure,wind,solar_and_uvi,rainfall"

WINDOWS = [
    (1460, 730, "1day", 365),
    (730, 365, "4hour", 30),
    (365, 90, "30min", 7),
    (90, 0, "5min", 1),
]

FIELDS = {
    ("outdoor", "temperature"): "temp_out_f",
    ("outdoor", "humidity"): "hum_out",
    ("outdoor", "feels_like"): "feels_f",
    ("outdoor", "dew_point"): "dew_f",
    ("indoor", "temperature"): "temp_in_f",
    ("indoor", "humidity"): "hum_in",
    ("pressure", "relative"): "pressure_inhg",
    ("wind", "wind_speed"): "wind_mph",
    ("wind", "wind_gust"): "gust_mph",
    ("wind", "wind_direction"): "wind_dir",
    ("solar_and_uvi", "solar"): "solar_wm2",
    ("solar_and_uvi", "uvi"): "uvi",
    ("rainfall", "rain_rate"): "rain_rate",
    ("rainfall", "daily"): "rain_daily",
}

COLUMNS = ["ts"] + list(FIELDS.values())


def fetch_history(env, start, end, cycle):
    params = urllib.parse.urlencode({
        "application_key": env["ECOWITT_APPLICATION_KEY"],
        "api_key": env["ECOWITT_API_KEY"],
        "mac": env["ECOWITT_MAC"],
        "start_date": start.strftime("%Y-%m-%d %H:%M:%S"),
        "end_date": end.strftime("%Y-%m-%d %H:%M:%S"),
        "cycle_type": cycle,
        "call_back": CALL_BACK,
    })
    with urllib.request.urlopen(f"{HISTORY_URL}?{params}", timeout=30) as r:
        return json.load(r)


def rows_from(data):
    if not isinstance(data, dict):
        return []
    by_ts = {}
    for (group, metric), col in FIELDS.items():
        series = data.get(group, {}).get(metric, {}).get("list", {})
        for ts, value in series.items():
            try:
                by_ts.setdefault(int(ts), {})[col] = float(value)
            except (TypeError, ValueError):
                continue
    return [tuple([ts] + [by_ts[ts].get(c) for c in COLUMNS[1:]]) for ts in sorted(by_ts)]


def main():
    env = load_env(ENV_PATH)
    conn = sqlite3.connect(DB_PATH, timeout=30)
    init_db(conn)
    now = datetime.now(timezone.utc).replace(microsecond=0, tzinfo=None)
    sql = f"INSERT OR IGNORE INTO readings ({', '.join(COLUMNS)}) VALUES ({', '.join('?' * len(COLUMNS))})"
    total = calls = 0
    for start_back, end_back, cycle, chunk_days in WINDOWS:
        cursor = now - timedelta(days=start_back)
        window_end = now - timedelta(days=end_back)
        while cursor < window_end:
            end = min(cursor + timedelta(days=chunk_days) - timedelta(seconds=1), window_end)
            try:
                payload = fetch_history(env, cursor, end, cycle)
                calls += 1
                if payload.get("code") == 0:
                    rows = rows_from(payload["data"])
                    if rows:
                        conn.executemany(sql, rows)
                        conn.commit()
                        total += len(rows)
                    print(f"{cycle} {cursor:%Y-%m-%d} to {end:%Y-%m-%d}: {len(rows)} rows", flush=True)
                else:
                    print(f"{cycle} {cursor:%Y-%m-%d}: API error {payload.get('code')} {payload.get('msg')}", flush=True)
            except Exception as e:
                print(f"{cycle} {cursor:%Y-%m-%d}: failed: {e}", flush=True)
            cursor = end + timedelta(seconds=1)
            time.sleep(1.2)
    print(f"done: {total} rows from {calls} calls", flush=True)


if __name__ == "__main__":
    main()
