import json
import os
import sqlite3
import sys
import time
from datetime import datetime, time as dtime, timedelta
from zoneinfo import ZoneInfo

from logger import ENV_PATH, load_env

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(BASE_DIR, "forecast"))

from local_forecast.forecast import Forecaster, Sensors  # noqa: E402
from local_forecast.history import HourlyHistory, issue_hour  # noqa: E402
from local_forecast.model import ModelSet  # noqa: E402

DB_PATH = os.path.join(BASE_DIR, "weather.db")
STATE_PATH = os.path.join(BASE_DIR, "forecast_state.json")
def station_location():
    """Latitude, longitude and elevation (metres) of the station, from keys.env."""
    env = load_env(ENV_PATH)
    try:
        return float(env["STATION_LAT"]), float(env["STATION_LON"]), float(env["STATION_ELEV_M"])
    except (KeyError, ValueError):
        raise SystemExit("Set STATION_LAT, STATION_LON and STATION_ELEV_M in keys.env")


LAT, LON, ELEV = station_location()
TZ = ZoneInfo("Europe/London")
HOURS = 24
SENSORS = Sensors(humidity=True, wind=True, wind_direction=True, rain=True)
HISTORY_SECONDS = 30 * 86400
LOOP_SECONDS = 60
# Bumped when the forecast method changes, so accuracy can score the current method only.
# 2 = aligned whole-hour issues + early-hour persistence blend.
FORECAST_VERSION = 2


def no_tide(_ts):
    return 0.0


def init_tables(conn):
    conn.executescript(
        """
        CREATE TABLE IF NOT EXISTS forecast_hours (
            issue_ts INTEGER, target_ts INTEGER, hours_ahead INTEGER,
            condition TEXT, temp REAL, humidity REAL, pressure REAL,
            precip_prob INTEGER, precip_amt REAL, wind REAL, bearing REAL,
            PRIMARY KEY (issue_ts, target_ts)
        );
        CREATE TABLE IF NOT EXISTS forecast_days (
            issue_ts INTEGER, date_ord INTEGER, condition TEXT,
            tmax REAL, tmin REAL, precip_prob INTEGER, precip_amt REAL, wind REAL,
            PRIMARY KEY (issue_ts, date_ord)
        );
        """
    )
    for column in ("raw_temp REAL", "correction REAL", "model_version INTEGER"):
        try:
            conn.execute(f"ALTER TABLE forecast_hours ADD COLUMN {column}")
        except sqlite3.OperationalError:
            pass  # already added
    conn.commit()


PRESSURE_IS_QFE = True


def qfe_to_qnh(hpa):
    return hpa * (1 - 0.0065 * ELEV / 288.15) ** -5.257


def canonical(row):
    ts, t_f, rh, p_inhg, wind_mph, wind_dir, rain_inhr, solar = row
    pressure = None if p_inhg is None else p_inhg * 33.8639
    if pressure is not None and PRESSURE_IS_QFE:
        pressure = qfe_to_qnh(pressure)
    return ts, dict(
        temperature=None if t_f is None else (t_f - 32) * 5 / 9,
        humidity=rh,
        wind_speed=None if wind_mph is None else wind_mph * 0.44704,
        wind_direction=wind_dir,
        pressure=pressure,
        rain_rate=None if rain_inhr is None else rain_inhr * 25.4,
        solar=solar,
    )


READ_COLS = "ts, temp_out_f, hum_out, pressure_inhg, wind_mph, wind_dir, rain_rate, solar_wm2"


def feed(conn, hist, since):
    last = since
    for row in conn.execute(f"SELECT {READ_COLS} FROM readings WHERE ts > ? ORDER BY ts", (since,)):
        ts, values = canonical(row)
        if values["temperature"] is not None:
            hist.add(ts, **values)
        last = ts
    return last


def todays_observed(hist, issue_local):
    midnight = datetime.combine(issue_local.date(), dtime(0), tzinfo=TZ).timestamp()
    end = issue_hour(time.time()) + 3600
    peaks = hist.peaks(int(midnight) + 1, int(end))
    if peaks is None:
        return None
    return peaks


def store(conn, issue, now, hourly, daily):
    conn.execute("DELETE FROM forecast_hours WHERE issue_ts = ?", (issue,))
    conn.execute("DELETE FROM forecast_days WHERE issue_ts = ?", (issue,))
    for h in hourly:
        target = int(now) + h.hours_ahead * 3600
        conn.execute(
            "INSERT INTO forecast_hours (issue_ts, target_ts, hours_ahead, condition, temp, humidity, pressure, "
            "precip_prob, precip_amt, wind, bearing, raw_temp, correction, model_version) "
            "VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
            (issue, target, h.hours_ahead, h.condition, h.temperature, h.humidity, h.pressure,
             h.precipitation_probability, h.precipitation_amount, h.wind_speed, h.wind_bearing,
             h.raw_temperature, h.temperature_correction, FORECAST_VERSION),
        )
    for d in daily:
        conn.execute(
            "INSERT INTO forecast_days VALUES (?,?,?,?,?,?,?,?)",
            (issue, d.date, d.condition, d.temperature, d.templow, d.precipitation_probability,
             d.precipitation_amount, d.wind_speed),
        )
    conn.commit()


def main():
    models = ModelSet.load()
    forecaster = Forecaster(models, LAT, LON, ELEV)
    if os.path.exists(STATE_PATH):
        with open(STATE_PATH) as f:
            state = json.load(f)
        forecaster.load(state.get("recal", {}))
        forecaster.load_pending(state.get("pending", {}))
    conn = sqlite3.connect(DB_PATH, timeout=30)
    init_tables(conn)
    hist = HourlyHistory()
    last_ts = feed(conn, hist, int(time.time()) - HISTORY_SECONDS)
    last_issue = None
    last_local_date = None

    while True:
        try:
            last_ts = feed(conn, hist, last_ts)
            now = time.time()
            issue = issue_hour(now)
            if issue != last_issue and hist.has(issue):
                issue_local = datetime.fromtimestamp(issue, TZ)
                local_date = issue_local.date().toordinal()
                midnight = datetime.combine(issue_local.date() + timedelta(days=1), dtime(0), tzinfo=TZ)
                hours_to_midnight = (midnight.timestamp() - issue) / 3600.0
                forecaster.verify(hist, issue, SENSORS)
                forecaster.run_issue(hist, issue, no_tide, hours_to_midnight, local_date, SENSORS)
                last_issue = issue
                last_local_date = local_date

                bearing = None
                latest = conn.execute(
                    "SELECT wind_dir, hum_out FROM readings ORDER BY ts DESC LIMIT 1"
                ).fetchone()
                humidity_now = latest[1] if latest else None
                if latest and latest[0] is not None:
                    bearing = round((latest[0] + 360) % 360)
                # Publish on the whole hour of the issue (not the few minutes after it),
                # so each hour has the lead it was trained and verified at, and one target
                # time shared by every issue.
                hourly = forecaster.hours(issue, no_tide, SENSORS, bearing, HOURS)
                hour_local = []
                for h in hourly:
                    t = datetime.fromtimestamp(issue + h.hours_ahead * 3600, TZ)
                    hour_local.append((t.date().toordinal(), t.hour))
                seen = None
                peaks = todays_observed(hist, datetime.fromtimestamp(now, TZ))
                if peaks is not None:
                    from local_forecast.forecast import Observed
                    seen = Observed(high=peaks[0], low=peaks[1], rain_mm=None)
                daily = forecaster.days(
                    SENSORS, humidity_now, datetime.fromtimestamp(now, TZ).date().toordinal(),
                    hourly, hour_local, seen,
                )
                store(conn, issue, issue, hourly, daily)
                with open(STATE_PATH, "w") as f:
                    json.dump({"recal": forecaster.dump(), "pending": forecaster.dump_pending()}, f)
                print(f"{time.strftime('%Y-%m-%d %H:%M:%S')} issued {issue} with {len(hourly)} hours", flush=True)
        except Exception as e:
            print(f"{time.strftime('%Y-%m-%d %H:%M:%S')} forecast failed: {e}", flush=True)
        time.sleep(LOOP_SECONDS)


if __name__ == "__main__":
    main()
