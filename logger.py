import json
import os
import sqlite3
import time
import urllib.request
import urllib.parse

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DB_PATH = os.path.join(BASE_DIR, "weather.db")
ENV_PATH = os.path.join(BASE_DIR, "keys.env")
POLL_SECONDS = 30
API_URL = "https://api.ecowitt.net/api/v3/device/real_time"


def load_env(path):
    env = {}
    with open(path) as f:
        for line in f:
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                k, v = line.split("=", 1)
                env[k.strip()] = v.strip()
    return env


def init_db(conn):
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS readings (
            ts INTEGER PRIMARY KEY,
            temp_out_f REAL,
            hum_out REAL,
            feels_f REAL,
            dew_f REAL,
            temp_in_f REAL,
            hum_in REAL,
            pressure_inhg REAL,
            wind_mph REAL,
            gust_mph REAL,
            wind_dir REAL,
            solar_wm2 REAL,
            uvi REAL,
            rain_rate REAL,
            rain_daily REAL,
            battery_console REAL,
            battery_array REAL
        )
        """
    )
    cols = [r[1] for r in conn.execute("PRAGMA table_info(readings)")]
    if "battery_array" not in cols:
        conn.execute("ALTER TABLE readings ADD COLUMN battery_array REAL")
    conn.commit()


def val(d, *keys):
    for k in keys:
        d = d.get(k) if isinstance(d, dict) else None
        if d is None:
            return None
    try:
        return float(d.get("value")) if isinstance(d, dict) else float(d)
    except (TypeError, ValueError):
        return None


def fetch(env):
    params = urllib.parse.urlencode({
        "application_key": env["ECOWITT_APPLICATION_KEY"],
        "api_key": env["ECOWITT_API_KEY"],
        "mac": env["ECOWITT_MAC"],
        "call_back": "all",
    })
    with urllib.request.urlopen(f"{API_URL}?{params}", timeout=20) as r:
        payload = json.load(r)
    if payload.get("code") != 0:
        raise RuntimeError(f"API error: {payload.get('msg')}")
    return payload["data"]


def to_row(data):
    ts_source = None
    for section in data.values():
        for item in section.values():
            if isinstance(item, dict) and "time" in item:
                ts_source = int(item["time"])
                break
        if ts_source:
            break
    if ts_source is None:
        return None
    o = data.get("outdoor", {})
    i = data.get("indoor", {})
    s = data.get("solar_and_uvi", {})
    w = data.get("wind", {})
    r = data.get("rainfall", {})
    p = data.get("pressure", {})
    b = data.get("battery", {})
    return (
        ts_source,
        val(o, "temperature"),
        val(o, "humidity"),
        val(o, "feels_like"),
        val(o, "dew_point"),
        val(i, "temperature"),
        val(i, "humidity"),
        val(p, "relative"),
        val(w, "wind_speed"),
        val(w, "wind_gust"),
        val(w, "wind_direction"),
        val(s, "solar"),
        val(s, "uvi"),
        val(r, "rain_rate"),
        val(r, "daily"),
        val(b, "console"),
        val(b, "sensor_array"),
    )


def main():
    env = load_env(ENV_PATH)
    conn = sqlite3.connect(DB_PATH)
    init_db(conn)
    while True:
        try:
            row = to_row(fetch(env))
            if row:
                conn.execute("INSERT OR IGNORE INTO readings VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)", row)
                conn.commit()
        except Exception as e:
            print(f"{time.strftime('%Y-%m-%d %H:%M:%S')} poll failed: {e}", flush=True)
        time.sleep(POLL_SECONDS)


if __name__ == "__main__":
    main()
