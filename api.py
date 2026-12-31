import json
import os
from bisect import bisect_left
from datetime import date, datetime, timedelta
import shutil
import sqlite3
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs
from zoneinfo import ZoneInfo

from logger import BASE_DIR, DB_PATH, ENV_PATH, load_env

sys.path.insert(0, os.path.join(BASE_DIR, "forecast"))
from local_forecast.recal import Recalibrator, SHIFT_SETTLE_HOURS, SHIFT_RATE  # noqa: E402

HOST = "127.0.0.1"
PORT = 8099
APP_DIR = os.path.join(BASE_DIR, "app")
APP_IPA = os.path.join(APP_DIR, "EcowittWeather.ipa")
APP_VERSION = os.path.join(APP_DIR, "version.json")
STATE_PATH = os.path.join(BASE_DIR, "forecast_state.json")

RANGES = {
    "1d": (86400, 300),
    "7d": (7 * 86400, 1800),
    "30d": (30 * 86400, 7200),
    "1y": (365 * 86400, 43200),
    "all": (None, 86400),
}

METRICS = [
    "temp_out_f", "hum_out", "feels_f", "dew_f", "temp_in_f", "hum_in",
    "pressure_inhg", "wind_mph", "gust_mph", "wind_dir", "solar_wm2", "uvi",
    "rain_rate", "rain_daily", "battery_console", "battery_array",
]


def row_to_dict(cur, row):
    return {d[0]: row[i] for i, d in enumerate(cur.description)}


def station_location():
    env = load_env(ENV_PATH)
    try:
        return float(env["STATION_LAT"]), float(env["STATION_LON"]), float(env["STATION_ELEV_M"])
    except (KeyError, ValueError):
        return None, None, 0.0


STATION_LAT, STATION_LON, STATION_ELEV_M = station_location()
QNH_FACTOR = (1 - 0.0065 * STATION_ELEV_M / 288.15) ** -5.257
TZ = ZoneInfo("Europe/London")
BENCHMARK_PROVIDER = "open_meteo"
RAIN_CALIBRATION_MIN_HOURS = 100


def history(conn, range_key):
    span, bucket = RANGES[range_key]
    now_ts = conn.execute("SELECT MAX(ts) FROM readings").fetchone()[0]
    if now_ts is None:
        return {"range": range_key, "bucket_seconds": bucket, "points": []}
    start = now_ts - span if span else 0
    cols = []
    for m in METRICS:
        cols.append(f"AVG({m}) AS {m}_avg, MIN({m}) AS {m}_min, MAX({m}) AS {m}_max")
    sql = f"""
        SELECT (ts / ?) * ? AS t, {', '.join(cols)}
        FROM readings
        WHERE ts >= ?
        GROUP BY t
        ORDER BY t
    """
    cur = conn.execute(sql, (bucket, bucket, start))
    points = []
    for row in cur.fetchall():
        d = row_to_dict(cur, row)
        p = {"t": d.pop("t")}
        for m in METRICS:
            scale = QNH_FACTOR if m == "pressure_inhg" else 1
            p[m] = {
                "avg": None if d[f"{m}_avg"] is None else d[f"{m}_avg"] * scale,
                "min": None if d[f"{m}_min"] is None else d[f"{m}_min"] * scale,
                "max": None if d[f"{m}_max"] is None else d[f"{m}_max"] * scale,
            }
        points.append(p)
    return {"range": range_key, "bucket_seconds": bucket, "points": points}


def forecast(conn):
    issue = conn.execute("SELECT MAX(issue_ts) FROM forecast_hours").fetchone()[0]
    if issue is None:
        return {"issued": None, "hours": [], "days": []}
    cur = conn.execute(
        "SELECT target_ts, hours_ahead, condition, temp, humidity, pressure, precip_prob, precip_amt, wind, bearing, "
        "raw_temp, correction FROM forecast_hours WHERE issue_ts = ? ORDER BY hours_ahead",
        (issue,),
    )
    hours = [row_to_dict(cur, r) for r in cur.fetchall()]
    cur = conn.execute(
        "SELECT date_ord, condition, tmax, tmin, precip_prob, precip_amt, wind "
        "FROM forecast_days WHERE issue_ts = ? ORDER BY date_ord",
        (issue,),
    )
    days = [row_to_dict(cur, r) for r in cur.fetchall()]
    return {"issued": issue, "hours": hours, "days": days}


METHOD = [
    "The station reads temperature, humidity, pressure, wind and rain every minute.",
    "For the first hours the forecast leans on the station's current reading, then gives the models more weight, reaching full weight after 24 hours.",
    "A Kalman filter smooths those readings into the current state, so one odd reading does not move the forecast.",
    "Local models, trained on airport observations, predict how the weather will change over the next 24 hours.",
    "The station then corrects each hour by what it has learned from its own past forecasts. Corrections are kept for each 3-hour part of the day and each forecast range.",
    "Corrections learn fastest in the first two weeks, then settle to a slower rate so one bad day cannot throw them off.",
    "Each correction is capped at 3 °C, so a faulty sensor cannot push the forecast far.",
    "Humidity comes from the forecast temperature and dew point. Rain chance is adjusted by what has happened at this station.",
    "The forecast model is ported from Local Weather Forecast by Leonard Pitzu and contributors (MIT).",
]
BUCKET_NAMES = ["1–3 h", "4–6 h", "7–12 h", "13–24 h"]


def learning_state():
    try:
        with open(STATE_PATH) as f:
            saved = json.load(f).get("recal", {})
    except (OSError, ValueError):
        return None
    recal = Recalibrator()
    recal.load(saved)
    shift = recal.shift["t"]
    return {
        "verified_hours": recal.verified,
        "temperature_verified_hours": recal.temp_verified,
        "rate_now": round(recal._shift_rate(), 3),
        "rate_settled": SHIFT_RATE,
        "settles_after_hours": SHIFT_SETTLE_HOURS,
        "bucket_names": BUCKET_NAMES,
        "bucket_average_c": [round(sum(row) / len(row), 2) for row in shift],
        "shift_c": [[round(x, 2) for x in row] for row in shift],
        "part_hours": 3,
        "max_shift_c": 3.0,
    }


def inputs(conn):
    conn.row_factory = sqlite3.Row
    row = conn.execute("SELECT * FROM readings ORDER BY ts DESC LIMIT 1").fetchone()
    earlier = None
    if row is not None:
        earlier = conn.execute(
            "SELECT pressure_inhg FROM readings WHERE ts <= ? AND pressure_inhg IS NOT NULL ORDER BY ts DESC LIMIT 1",
            (row["ts"] - 3 * 3600,),
        ).fetchone()
    conn.row_factory = None
    if row is None:
        return None
    pressure = row["pressure_inhg"]
    change = None
    if pressure is not None and earlier is not None:
        change = round((pressure - earlier[0]) * QNH_FACTOR, 3)
    f_to_c = lambda f: None if f is None else round((f - 32) * 5 / 9, 1)
    return {
        "reading_age_s": int(time.time()) - row["ts"],
        "temp_c": f_to_c(row["temp_out_f"]),
        "feels_c": f_to_c(row["feels_f"]),
        "dew_point_c": f_to_c(row["dew_f"]),
        "humidity": row["hum_out"],
        "pressure_inhg": None if pressure is None else round(pressure * QNH_FACTOR, 2),
        "pressure_change_3h_inhg": change,
        "wind_mph": row["wind_mph"],
        "gust_mph": row["gust_mph"],
        "solar_wm2": row["solar_wm2"],
        "rain_rate_inhr": row["rain_rate"],
    }


def explain(conn):
    issue = conn.execute("SELECT MAX(issue_ts) FROM forecast_hours").fetchone()[0]
    hours = []
    if issue is not None:
        cur = conn.execute(
            "SELECT target_ts, hours_ahead, condition, temp, raw_temp, correction, precip_prob, wind "
            "FROM forecast_hours WHERE issue_ts = ? ORDER BY hours_ahead",
            (issue,),
        )
        hours = [row_to_dict(cur, r) for r in cur.fetchall()]
    return {
        "issued": issue,
        "inputs": inputs(conn),
        "learning": learning_state(),
        "hours": hours,
        "accuracy": accuracy(conn),
        "method": METHOD,
    }


WET_HOUR_MM = 0.2  # the model's definition of a wet hour
WET_HOUR_MINUTES = 30  # readings needed in an hour before it can be judged


def rain_hours(conn, hours):
    """Rain (mm) and reading count in each hour's window [hour - 30 min, hour + 30 min).

    The models learn a wet hour from the same window; rain is the sum of each positive
    increase of the gauge's daily total (a midnight reset is ignored).  A gap over
    3 minutes between readings is skipped, so rain missed while the station was offline
    is not blamed on one hour.
    """
    if not hours:
        return {}
    lo, hi = min(hours) - 1800, max(hours) + 1800
    rows = conn.execute(
        "SELECT ts, rain_daily FROM readings WHERE ts BETWEEN ? AND ? ORDER BY ts",
        (lo - 300, hi),
    ).fetchall()
    times, prefix = [], [0.0]
    prev_ts = prev_val = None
    for ts, val in rows:
        delta = 0.0
        if val is not None and prev_val is not None and 0 < ts - prev_ts <= 180 and val > prev_val:
            delta = (val - prev_val) * 25.4
        prev_ts, prev_val = ts, val
        times.append(ts)
        prefix.append(prefix[-1] + delta)
    out = {}
    for hour in hours:
        a = bisect_left(times, hour - 1800)
        b = bisect_left(times, hour + 1800)
        out[hour] = (prefix[b] - prefix[a], b - a)
    return out


def current_method(conn):
    """The newest forecast method version stored, or None for databases without the column."""
    try:
        row = conn.execute("SELECT MAX(model_version) FROM forecast_hours").fetchone()
    except sqlite3.OperationalError:
        return None
    return None if row is None else row[0]


def accuracy(conn):
    """Scores each forecast once per target hour, against one measurement per target hour.

    Only forecasts from the current method version are scored.  For each lead bucket, a target
    hour counts once: the earliest issue that forecast it at a lead inside the bucket.  The
    measured value is the mean of readings within 30 minutes of the target.  Temperature also
    shows a persistence baseline ("same as now").  Open-Meteo forecasts stored in
    benchmark_hours are scored on the same hours only as an external benchmark; they never
    feed the local forecast.
    """
    now = int(time.time())
    version = current_method(conn)
    vfilter = "" if version is None else " AND model_version = ?"
    vargs = () if version is None else (version,)
    buckets = [("1-3h", 1, 3), ("4-6h", 4, 6), ("7-12h", 7, 12), ("13-24h", 13, 24)]

    try:
        benchmark_rows = conn.execute(
            "SELECT issue_ts, target_ts, temp, humidity, pressure, wind, precip_mm "
            "FROM benchmark_hours WHERE provider = ?",
            (BENCHMARK_PROVIDER,),
        ).fetchall()
        benchmarks = {(int(r[0]), int(r[1])): r[2:] for r in benchmark_rows}
    except sqlite3.OperationalError:
        benchmark_rows = []
        benchmarks = {}

    observed_cache = {}

    def observed(ts):
        if ts not in observed_cache:
            row = conn.execute(
                "SELECT AVG(temp_out_f), AVG(hum_out), AVG(pressure_inhg), AVG(wind_mph) "
                "FROM readings WHERE ts BETWEEN ? AND ?",
                (ts - 1800, ts + 1800),
            ).fetchone()
            if row is None or all(v is None for v in row):
                observed_cache[ts] = None
            else:
                t = None if row[0] is None else (row[0] - 32) * 5 / 9
                p = None if row[2] is None else row[2] * 33.8639 * QNH_FACTOR
                w = None if row[3] is None else row[3] * 0.44704
                observed_cache[ts] = (t, row[1], p, w)
        return observed_cache[ts]

    def nearest_temp(ts):
        row = conn.execute(
            "SELECT temp_out_f FROM readings WHERE ts BETWEEN ? AND ? ORDER BY ABS(ts - ?) LIMIT 1",
            (ts - 600, ts + 600, ts),
        ).fetchone()
        return None if row is None or row[0] is None else (row[0] - 32) * 5 / 9

    def mean(values):
        return sum(values) / len(values) if values else None

    def rounded(values):
        m = mean(values)
        return None if m is None else round(m, 2)

    temp, wind, humidity, pressure = {}, {}, {}, {}
    for label, lo, hi in buckets:
        rows = conn.execute(
            """
            SELECT target_ts, MIN(issue_ts), temp, humidity, pressure, wind, precip_amt
            FROM forecast_hours
            WHERE hours_ahead BETWEEN ? AND ? AND target_ts <= ?{vfilter}
            GROUP BY target_ts
            """.format(vfilter=vfilter),
            (lo, hi, now) + vargs,
        ).fetchall()
        t_err, t_bias, persist_err, t_bench = [], [], [], []
        w_err, w_bias, w_bench = [], [], []
        h_err, h_bias, h_bench = [], [], []
        p_err, p_bias, p_bench = [], [], []
        cached = {}
        for target, issue, ft, fh, fp, fw, _famt in rows:
            obs = observed(target)
            if obs is None:
                continue
            ot, oh, op, ow = obs
            if ft is not None and ot is not None:
                t_err.append(abs(ft - ot))
                t_bias.append(ft - ot)
                if issue not in cached:
                    cached[issue] = nearest_temp(issue)
                if cached[issue] is not None:
                    persist_err.append(abs(cached[issue] - ot))
            b = benchmarks.get((issue, target))
            if b is not None:
                bt, bh, bp, bw, _bm = b
                if ft is not None and ot is not None and bt is not None:
                    t_bench.append(abs(bt - ot))
                if fw is not None and ow is not None and bw is not None:
                    w_bench.append(abs(bw - ow))
                if fh is not None and oh is not None and bh is not None:
                    h_bench.append(abs(bh - oh))
                if fp is not None and op is not None and bp is not None:
                    p_bench.append(abs(bp - op))
            if fw is not None and ow is not None:
                w_err.append(abs(fw - ow))
                w_bias.append(fw - ow)
            if fh is not None and oh is not None:
                h_err.append(abs(fh - oh))
                h_bias.append(fh - oh)
            if fp is not None and op is not None:
                p_err.append(abs(fp - op))
                p_bias.append(fp - op)
        temp[label] = {
            "hours": len(t_err),
            "mae_c": rounded(t_err),
            "persistence_mae_c": rounded(persist_err),
            "bias_c": rounded(t_bias),
            "benchmark_mae_c": rounded(t_bench),
            "benchmark_hours": len(t_bench),
        }
        wind[label] = {
            "hours": len(w_err),
            "mae_ms": rounded(w_err),
            "bias_ms": rounded(w_bias),
            "benchmark_mae_ms": rounded(w_bench),
            "benchmark_hours": len(w_bench),
        }
        humidity[label] = {
            "hours": len(h_err),
            "mae_pct": rounded(h_err),
            "bias_pct": rounded(h_bias),
            "benchmark_mae_pct": rounded(h_bench),
            "benchmark_hours": len(h_bench),
        }
        pressure[label] = {
            "hours": len(p_err),
            "mae_hpa": rounded(p_err),
            "bias_hpa": rounded(p_bias),
            "benchmark_mae_hpa": rounded(p_bench),
            "benchmark_hours": len(p_bench),
        }

    # Rain is judged as the model defines a wet hour: at least 0.2 mm in the hour's
    # window around the hour, not a single drizzly minute.  One forecast per finished
    # hour: the freshest issue.  Targets are snapped to the whole hour.
    latest = {}
    for target, issue, prob, amt in conn.execute(
        "SELECT target_ts, issue_ts, precip_prob, precip_amt FROM forecast_hours "
        "WHERE precip_prob IS NOT NULL AND target_ts + 1800 <= ?" + vfilter + " ORDER BY issue_ts",
        (now,) + vargs,
    ):
        hour = ((target + 1800) // 3600) * 3600
        if hour + 1800 <= now:
            latest[hour] = (prob, amt, issue)
    windows = rain_hours(conn, list(latest))
    scored = []
    amount_err, amount_forecast, amount_measured, amount_bench = [], [], [], []
    for hour, (prob, amt, issue) in latest.items():
        mm, n = windows[hour]
        if n < WET_HOUR_MINUTES:
            continue
        scored.append((prob, mm >= WET_HOUR_MM))
        amt = amt or 0.0
        amount_err.append(abs(amt - mm))
        amount_forecast.append(amt)
        amount_measured.append(mm)
        b = benchmarks.get((issue, hour))
        if b is not None and b[4] is not None:
            amount_bench.append(abs(b[4] - mm))
    rain = {}
    for label, lo, hi in [("likely", 50, 100), ("unlikely", 0, 49)]:
        group = [wet for prob, wet in scored if lo <= prob <= hi]
        rain[label] = {"hours": len(group), "rain_happened_pct": round(100 * sum(group) / len(group)) if group else None}

    # Daily high/low, using the day-ahead forecast (latest issue before local midnight).
    today_ord = datetime.now(TZ).date().toordinal()
    daily_days = []
    for (ordinal,) in conn.execute(
        "SELECT DISTINCT date_ord FROM forecast_days WHERE date_ord < ? ORDER BY date_ord", (today_ord,)
    ).fetchall():
        day = date.fromordinal(int(ordinal))
        start_dt = datetime(day.year, day.month, day.day, tzinfo=TZ)
        end_dt = start_dt + timedelta(days=1)
        row = conn.execute(
            "SELECT issue_ts, tmax, tmin, precip_prob, precip_amt FROM forecast_days "
            "WHERE date_ord = ? AND issue_ts < ? ORDER BY issue_ts DESC LIMIT 1",
            (ordinal, int(start_dt.timestamp())),
        ).fetchone()
        if row is None:
            continue
        obs = conn.execute(
            "SELECT MAX(temp_out_f), MIN(temp_out_f), COUNT(*), MAX(rain_daily) "
            "FROM readings WHERE ts >= ? AND ts < ?",
            (int(start_dt.timestamp()), int(end_dt.timestamp())),
        ).fetchone()
        if obs is None or obs[2] is None or obs[2] < 1000 or obs[0] is None:
            continue
        high_c = (obs[0] - 32) * 5 / 9
        low_c = (obs[1] - 32) * 5 / 9
        daily_days.append({
            "date_ord": int(ordinal),
            "issue_ts": row[0],
            "forecast_high_c": row[1],
            "forecast_low_c": row[2],
            "observed_high_c": round(high_c, 1),
            "observed_low_c": round(low_c, 1),
            "high_error_c": round(high_c - row[1], 2),
            "low_error_c": round(low_c - row[2], 2),
            "forecast_rain_prob": row[3],
            "forecast_rain_mm": row[4],
            "observed_rain_mm": round((obs[3] or 0) * 25.4, 1),
        })
    daily = {
        "days_checked": len(daily_days),
        "high_mae_c": rounded([abs(d["high_error_c"]) for d in daily_days]),
        "low_mae_c": rounded([abs(d["low_error_c"]) for d in daily_days]),
        "days": daily_days,
    }

    return {
        "temperature": temp,
        "wind": wind,
        "humidity": humidity,
        "pressure": pressure,
        "rain": rain,
        "rain_amount": {
            "hours": len(amount_err),
            "mae_mm": rounded(amount_err),
            "forecast_mm": round(sum(amount_forecast), 1) if amount_forecast else None,
            "measured_mm": round(sum(amount_measured), 1) if amount_measured else None,
            "benchmark_mae_mm": rounded(amount_bench),
            "benchmark_hours": len(amount_bench),
        },
        "daily": daily,
        "rain_calibration": {
            "hours_checked": len(scored),
            "hours_needed": RAIN_CALIBRATION_MIN_HOURS,
            "active": len(scored) >= RAIN_CALIBRATION_MIN_HOURS,
        },
        "method_version": version,
        "scored_note": "Only forecasts from the current method are scored.",
        "scored_hours_note": "one score per forecast target hour",
        "rain_definition": "a wet hour has at least 0.2 mm of rain (at least 30 minutes of readings)",
        "benchmark_provider": "Open-Meteo",
        "benchmark_rows": len(benchmark_rows),
        "benchmark_scored_hours": sum(int(v.get("benchmark_hours") or 0) for v in temp.values()),
        "benchmark_note": "Open-Meteo is used only as a benchmark, never as input to the forecast.",
    }


def stats(conn):
    now = int(time.time())
    row = conn.execute(
        "SELECT ts, battery_console, battery_array, solar_wm2, uvi FROM readings ORDER BY ts DESC LIMIT 1"
    ).fetchone()
    solar = conn.execute(
        "SELECT MAX(solar_wm2), AVG(solar_wm2) FROM readings WHERE ts >= ? AND solar_wm2 > 0", (now - 86400,)
    ).fetchone()
    battery = conn.execute(
        "SELECT MIN(battery_console), AVG(battery_console), MAX(battery_console), "
        "SUM(CASE WHEN battery_array IS NOT NULL AND battery_array != 0 THEN 1 ELSE 0 END), "
        "COUNT(battery_array) FROM readings WHERE ts >= ?", (now - 86400,)
    ).fetchone()
    meta = conn.execute("SELECT COUNT(*), MIN(ts), MAX(ts) FROM readings").fetchone()
    out = {
        "ts": meta[2],
        "battery_console": row[1] if row else None,
        "battery_array": row[2] if row else None,
        "solar_now": row[3] if row else None,
        "uvi_now": row[4] if row else None,
        "solar_peak_24h": solar[0],
        "solar_avg_24h": None if solar[1] is None else round(solar[1], 1),
        "battery_min_24h": battery[0],
        "battery_avg_24h": None if battery[1] is None else round(battery[1], 2),
        "battery_max_24h": battery[2],
        "array_low_readings_24h": battery[3] if battery[3] is not None else 0,
        "array_samples_24h": battery[4] or 0,
        "readings_24h": conn.execute("SELECT COUNT(*) FROM readings WHERE ts >= ?", (now - 86400,)).fetchone()[0],
        "readings": meta[0],
        "first_ts": meta[1],
    }
    return out


def current(conn):
    conn.row_factory = sqlite3.Row
    row = conn.execute("SELECT * FROM readings ORDER BY ts DESC LIMIT 1").fetchone()
    conn.row_factory = None
    if not row:
        return None
    data = dict(row)
    if data.get("pressure_inhg") is not None:
        data["pressure_inhg"] = round(data["pressure_inhg"] * QNH_FACTOR, 2)
    data["qnh_factor"] = round(QNH_FACTOR, 6)
    return data


def verify(conn, hours):
    """Forecast against measurement for each hour in the window, using the freshest forecast for each hour."""
    now = int(time.time())
    start = now - hours * 3600
    version = current_method(conn)
    vfilter = "" if version is None else " AND model_version = ?"
    vargs = () if version is None else (version,)
    rows = conn.execute(
        """
        SELECT target_ts, MIN(hours_ahead), temp, wind, pressure, humidity FROM forecast_hours
        WHERE target_ts BETWEEN ? AND ? AND target_ts % 3600 = 0{vfilter}
        GROUP BY target_ts ORDER BY target_ts
        """.format(vfilter=vfilter),
        (start, now) + vargs,
    ).fetchall()
    points = []
    for target, lead, forecast_t, forecast_wind, forecast_pressure, forecast_humidity in rows:
        row = conn.execute(
            "SELECT AVG(temp_out_f), AVG(wind_mph), AVG(pressure_inhg), AVG(hum_out) "
            "FROM readings WHERE ts BETWEEN ? AND ?",
            (target - 1800, target + 1800),
        ).fetchone()
        measured_c = None if row[0] is None else round((row[0] - 32) * 5 / 9, 2)
        measured_wind_ms = None if row[1] is None else round(row[1] * 0.44704, 2)
        measured_pressure_hpa = None if row[2] is None else round(row[2] * 33.8639 * QNH_FACTOR, 1)
        measured_humidity = None if row[3] is None else round(row[3], 1)
        points.append({
            "t": target,
            "lead_hours": lead,
            "forecast_c": None if forecast_t is None else round(forecast_t, 2),
            "measured_c": measured_c,
            "wind_forecast_ms": None if forecast_wind is None else round(forecast_wind, 2),
            "wind_measured_ms": measured_wind_ms,
            "pressure_forecast_hpa": None if forecast_pressure is None else round(forecast_pressure, 1),
            "pressure_measured_hpa": measured_pressure_hpa,
            "humidity_forecast": None if forecast_humidity is None else round(forecast_humidity, 1),
            "humidity_measured": measured_humidity,
        })
    return {"hours": hours, "points": points}


# (metric column, whether a low record makes sense)
RECORD_METRICS = [
    ("temp_out_f", True),
    ("feels_f", True),
    ("dew_f", True),
    ("hum_out", True),
    ("pressure_inhg", True),
    ("wind_mph", True),
    ("gust_mph", True),
    ("solar_wm2", True),
    ("uvi", True),
    ("temp_in_f", True),
    ("hum_in", True),
    ("rain_rate", False),
    ("rain_daily", False),
]


def records(conn, range_key):
    """All-time (or in-range) station records with when each was set."""
    span, _ = RANGES[range_key]
    data = {"range": range_key, "from": None, "to": None, "records": {}}
    to_ts = conn.execute("SELECT MAX(ts) FROM readings").fetchone()[0]
    if to_ts is None:
        return data
    start = None if span is None else to_ts - span
    row = conn.execute("SELECT MIN(ts) FROM readings" + ("" if start is None else " WHERE ts >= ?"),
                       () if start is None else (start,)).fetchone()
    data["from"] = row[0]
    data["to"] = to_ts
    for metric, has_low in RECORD_METRICS:
        where = f"{metric} IS NOT NULL" + ("" if start is None else " AND ts >= ?")
        args = () if start is None else (start,)
        high = conn.execute(
            f"SELECT ts, MAX({metric}) FROM readings WHERE {where}", args
        ).fetchone()
        entry = {}
        if high[1] is not None:
            scale = QNH_FACTOR if metric == "pressure_inhg" else 1
            entry["high"] = {"value": high[1] * scale, "ts": high[0]}
        if has_low:
            low = conn.execute(
                f"SELECT ts, MIN({metric}) FROM readings WHERE {where}", args
            ).fetchone()
            if low[1] is not None:
                scale = QNH_FACTOR if metric == "pressure_inhg" else 1
                entry["low"] = {"value": low[1] * scale, "ts": low[0]}
        if entry:
            data["records"][metric] = entry
    return data


def daily(conn, days):
    """One row per local calendar day, newest first."""
    rows = conn.execute(
        """
        SELECT date(ts, 'unixepoch', 'localtime') AS d,
               MAX(temp_out_f), MIN(temp_out_f), AVG(hum_out), MAX(gust_mph), MAX(wind_mph),
               MAX(rain_daily), MAX(solar_wm2), COUNT(*)
        FROM readings GROUP BY d ORDER BY d DESC LIMIT ?
        """,
        (days,),
    ).fetchall()
    out = []
    for r in rows:
        out.append({
            "date": r[0],
            "high_c": None if r[1] is None else round((r[1] - 32) * 5 / 9, 1),
            "low_c": None if r[2] is None else round((r[2] - 32) * 5 / 9, 1),
            "humidity": None if r[3] is None else round(r[3], 0),
            "gust_mph": r[4],
            "wind_mph": r[5],
            "rain_in": r[6],
            "peak_solar": r[7],
            "readings": r[8],
            "complete": r[8] >= 1000,
        })
    return {"days": out}


def health(conn):
    now = int(time.time())
    last = conn.execute("SELECT MAX(ts) FROM readings").fetchone()[0]
    issued = conn.execute("SELECT MAX(issue_ts) FROM forecast_hours").fetchone()[0]
    disk = shutil.disk_usage("/")
    try:
        with open("/proc/uptime") as f:
            uptime = float(f.read().split()[0])
    except OSError:
        uptime = None
    return {
        "ts": now,
        "last_reading_ts": last,
        "reading_age_s": None if last is None else now - last,
        "forecast_issued_ts": issued,
        "forecast_age_s": None if issued is None else now - issued,
        "readings_total": conn.execute("SELECT COUNT(*) FROM readings").fetchone()[0],
        "latitude": STATION_LAT,
        "longitude": STATION_LON,
        "qnh_factor": round(QNH_FACTOR, 6),
        "database_bytes": os.path.getsize(DB_PATH),
        "disk_free_bytes": disk.free,
        "disk_total_bytes": disk.total,
        "load_1m": round(os.getloadavg()[0], 2),
        "system_uptime_s": None if uptime is None else int(uptime),
    }


class Handler(BaseHTTPRequestHandler):
    token = None

    def _send(self, code, body):
        data = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def _send_file(self, path, content_type):
        with open(path, "rb") as f:
            data = f.read()
        self.send_response(200)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Content-Disposition", 'attachment; filename="EcowittWeather.ipa"')
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        url = urlparse(self.path)
        query = parse_qs(url.query)
        if url.path == "/api/health":
            return self._send(200, {"ok": True})
        if url.path == "/api/app/ipa":
            if query.get("t", [""])[0] != self.token:
                return self._send(401, {"error": "unauthorized"})
            return self._send_file(APP_IPA, "application/octet-stream")
        if self.headers.get("X-Token") != self.token:
            return self._send(401, {"error": "unauthorized"})
        if url.path == "/api/app/manifest":
            with open(APP_VERSION) as f:
                info = json.load(f)
            info["ipa_url"] = f"https://{self.headers.get('Host')}/api/app/ipa?t={self.token}"
            return self._send(200, info)
        conn = sqlite3.connect(DB_PATH)
        try:
            if url.path == "/api/current":
                data = current(conn)
                return self._send(200 if data else 404, data or {"error": "no data yet"})
            if url.path == "/api/stats":
                return self._send(200, stats(conn))
            if url.path == "/api/forecast":
                return self._send(200, forecast(conn))
            if url.path == "/api/forecast/explain":
                return self._send(200, explain(conn))
            if url.path == "/api/forecast/accuracy":
                return self._send(200, accuracy(conn))
            if url.path == "/api/verify":
                hours = min(max(int(query.get("hours", ["24"])[0]), 1), 168)
                return self._send(200, verify(conn, hours))
            if url.path == "/api/daily":
                days = min(max(int(query.get("days", ["30"])[0]), 1), 365)
                return self._send(200, daily(conn, days))
            if url.path == "/api/records":
                rng = query.get("range", ["all"])[0]
                if rng not in RANGES:
                    return self._send(400, {"error": "range must be one of " + ", ".join(RANGES)})
                return self._send(200, records(conn, rng))
            if url.path == "/api/status":
                return self._send(200, health(conn))
            if url.path == "/api/history":
                rng = parse_qs(url.query).get("range", ["1d"])[0]
                if rng not in RANGES:
                    return self._send(400, {"error": "range must be one of " + ", ".join(RANGES)})
                return self._send(200, history(conn, rng))
            return self._send(404, {"error": "not found"})
        finally:
            conn.close()

    def log_message(self, fmt, *args):
        pass


def main():
    Handler.token = load_env(ENV_PATH)["WEATHER_TOKEN"]
    ThreadingHTTPServer((HOST, PORT), Handler).serve_forever()


if __name__ == "__main__":
    main()
