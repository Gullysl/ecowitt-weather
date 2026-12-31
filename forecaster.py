import json
import os
import sqlite3
import sys
import time
import urllib.parse
import urllib.request
from datetime import date, datetime, time as dtime, timedelta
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


LAT = LON = 0.0
ELEV = 0.0
TZ = ZoneInfo("Europe/London")
HOURS = 24
SENSORS = Sensors(humidity=True, wind=True, wind_direction=True, rain=True)
HISTORY_SECONDS = 30 * 86400
LOOP_SECONDS = 60
# Bumped when the forecast method changes, so accuracy can score the current method only.
# 2 = aligned whole-hour issues + early-hour persistence blend.
FORECAST_VERSION = 2
# Rain probability calibration starts once this many finished hours have been scored.
CALIBRATION_MIN_HOURS = 100
RAIN_WET_MM = 0.2
BENCHMARK_PROVIDER = "open_meteo"
BENCHMARK_URL = "https://api.open-meteo.com/v1/forecast"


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
        CREATE TABLE IF NOT EXISTS benchmark_hours (
            provider TEXT, issue_ts INTEGER, target_ts INTEGER,
            temp REAL, humidity REAL, pressure REAL, wind REAL,
            precip_mm REAL, precip_prob INTEGER,
            PRIMARY KEY (provider, issue_ts, target_ts)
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


def fetch_open_meteo(issue):
    """Open-Meteo forecast for the same target hours, stored only as a benchmark."""
    params = urllib.parse.urlencode({
        "latitude": LAT,
        "longitude": LON,
        "hourly": "temperature_2m,relative_humidity_2m,pressure_msl,wind_speed_10m,precipitation,precipitation_probability",
        "wind_speed_unit": "ms",
        "timeformat": "unixtime",
        "timezone": "UTC",
        "forecast_days": 3,
    })
    with urllib.request.urlopen(f"{BENCHMARK_URL}?{params}", timeout=15) as r:
        payload = json.load(r)
    h = payload["hourly"]
    wanted = {issue + k * 3600: k for k in range(1, HOURS + 1)}
    rows = []
    for i, ts in enumerate(h["time"]):
        ts = int(ts)
        if ts in wanted:
            rows.append((
                BENCHMARK_PROVIDER, issue, ts,
                h["temperature_2m"][i], h["relative_humidity_2m"][i],
                h["pressure_msl"][i], h["wind_speed_10m"][i],
                h["precipitation"][i], h["precipitation_probability"][i],
            ))
    return rows


def store_benchmark(conn, issue):
    """Fetch and save the external benchmark; failure must never affect the forecast."""
    try:
        rows = fetch_open_meteo(issue)
        conn.execute("DELETE FROM benchmark_hours WHERE provider = ? AND issue_ts = ?", (BENCHMARK_PROVIDER, issue))
        conn.executemany(
            "INSERT OR REPLACE INTO benchmark_hours "
            "(provider, issue_ts, target_ts, temp, humidity, pressure, wind, precip_mm, precip_prob) "
            "VALUES (?,?,?,?,?,?,?,?,?)",
            rows,
        )
        conn.commit()
    except Exception as e:
        print(f"{time.strftime('%Y-%m-%d %H:%M:%S')} benchmark failed: {e}", flush=True)


def _hour_rain(conn, hour):
    """Rain (mm) and reading count in [hour - 30 min, hour + 30 min)."""
    rows = conn.execute(
        "SELECT ts, rain_daily FROM readings WHERE ts BETWEEN ? AND ? ORDER BY ts",
        (hour - 2100, hour + 1800),
    ).fetchall()
    total, count, prev = 0.0, 0, None
    for ts, val in rows:
        if hour - 1800 <= ts < hour + 1800:
            count += 1
        if (prev is not None and val is not None and prev[1] is not None
                and 0 < ts - prev[0] <= 180 and val > prev[1]
                and hour - 1800 <= ts < hour + 1800):
            total += (val - prev[1]) * 25.4
        prev = (ts, val)
    return total, count


def rain_pairs(conn, issue, version):
    """(forecast probability, wet?) for each finished hour from the current method."""
    latest = {}
    for target, prob in conn.execute(
        "SELECT target_ts, precip_prob FROM forecast_hours "
        "WHERE precip_prob IS NOT NULL AND target_ts + 1800 <= ? AND model_version = ? ORDER BY issue_ts",
        (issue, version),
    ):
        hour = ((target + 1800) // 3600) * 3600
        if hour + 1800 <= issue:
            latest[hour] = prob
    pairs = []
    for hour, prob in latest.items():
        mm, n = _hour_rain(conn, hour)
        if n >= 30:
            pairs.append((prob / 100.0, 1.0 if mm >= RAIN_WET_MM else 0.0))
    return pairs


def calibration_curve(conn, issue, version):
    """Smoothed, monotonic probability calibration; None until enough hours are checked."""
    pairs = rain_pairs(conn, issue, version)
    if len(pairs) < CALIBRATION_MIN_HOURS:
        return None
    counts, wets = [0] * 5, [0.0] * 5
    for p, wet in pairs:
        b = min(4, max(0, int(p / 0.2)))
        counts[b] += 1
        wets[b] += wet
    base = sum(wets) / len(pairs)
    prior = 20.0
    pts = [
        [0.1 + 0.2 * i, (wets[i] + prior * base) / (counts[i] + prior), counts[i] + prior]
        for i in range(5)
    ]
    # Pool adjacent violators so calibrated probability never falls as the forecast rises.
    i = 1
    while i < len(pts):
        if pts[i - 1][1] > pts[i][1]:
            c1, r1, w1 = pts[i - 1]
            c2, r2, w2 = pts[i]
            pts[i - 1:i + 1] = [[(c1 * w1 + c2 * w2) / (w1 + w2), (r1 * w1 + r2 * w2) / (w1 + w2), w1 + w2]]
            i = max(1, i - 1)
        else:
            i += 1
    xs = [0.0] + [p[0] for p in pts] + [1.0]
    ys = [0.0] + [p[1] for p in pts] + [1.0]
    return xs, ys


def apply_calibration(p, curve):
    xs, ys = curve
    for i in range(1, len(xs)):
        if p <= xs[i]:
            span = xs[i] - xs[i - 1]
            t = (p - xs[i - 1]) / span if span > 0 else 0.0
            return ys[i - 1] + t * (ys[i] - ys[i - 1])
    return ys[-1]


def learn_finished_day(hist, forecaster, local_date):
    """Teach the daily models (high/low/wet-day, 1 and 2 days ahead) from a finished day.

    Called every issue for yesterday: verify_day consumes the saved day snapshots, so it
    only learns once per forecast range, and a restart later in the day still catches up.
    """
    yesterday = local_date - 1
    day = date.fromordinal(yesterday)
    next_day = day + timedelta(days=1)
    start = int(datetime(day.year, day.month, day.day, tzinfo=TZ).timestamp())
    end = int(datetime(next_day.year, next_day.month, next_day.day, tzinfo=TZ).timestamp())
    # An hour belongs to the day it ends in, as in training.
    hours = hist.observed(start + 1, end + 1)
    if len(hours) < 20:
        return
    temps = [t for _h, t, _r in hours if t == t]
    rain = [r for _h, _t, r in hours if r == r]
    if len(temps) < 20:
        return
    wet = (1.0 if sum(rain) >= 0.2 else 0.0) if len(rain) >= 20 else None
    forecaster.verify_day(yesterday, max(temps), min(temps), wet)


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
    global LAT, LON, ELEV
    LAT, LON, ELEV = station_location()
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
                learn_finished_day(hist, forecaster, local_date)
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
                curve = calibration_curve(conn, issue, FORECAST_VERSION)
                if curve is not None:
                    for h in hourly:
                        p = apply_calibration(h.precipitation_probability / 100.0, curve)
                        h.precipitation_probability = int(round(100 * max(0.0, min(1.0, p))))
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
                store_benchmark(conn, issue)
                with open(STATE_PATH, "w") as f:
                    json.dump({"recal": forecaster.dump(), "pending": forecaster.dump_pending()}, f)
                print(f"{time.strftime('%Y-%m-%d %H:%M:%S')} issued {issue} with {len(hourly)} hours", flush=True)
        except Exception as e:
            print(f"{time.strftime('%Y-%m-%d %H:%M:%S')} forecast failed: {e}", flush=True)
        time.sleep(LOOP_SECONDS)


if __name__ == "__main__":
    main()
