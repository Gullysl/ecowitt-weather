#!/usr/bin/env python3
"""Make a consistent SQLite backup of the weather database and forecast state."""
import glob
import os
import shutil
import sqlite3
import time

BASE = os.path.dirname(os.path.abspath(__file__))
DB = os.path.join(BASE, "weather.db")
STATE = os.path.join(BASE, "forecast_state.json")
OUT = os.path.join(BASE, "backups")
KEEP = 30


def main():
    os.makedirs(OUT, exist_ok=True)
    os.chmod(OUT, 0o700)
    stamp = time.strftime("%Y%m%d-%H%M%S")
    dest = os.path.join(OUT, f"weather-{stamp}.db")
    src = sqlite3.connect(f"file:{DB}?mode=ro", uri=True)
    dst = sqlite3.connect(dest)
    try:
        with dst:
            src.backup(dst)
    finally:
        dst.close()
        src.close()
    os.chmod(dest, 0o600)
    if os.path.exists(STATE):
        state_dest = os.path.join(OUT, f"forecast-state-{stamp}.json")
        shutil.copy2(STATE, state_dest)
        os.chmod(state_dest, 0o600)
    dbs = sorted(glob.glob(os.path.join(OUT, "weather-*.db")))
    for old in dbs[:-KEEP]:
        os.remove(old)
        old_stamp = os.path.basename(old)[len("weather-"):-3]
        old_state = os.path.join(OUT, f"forecast-state-{old_stamp}.json")
        if os.path.exists(old_state):
            os.remove(old_state)
    print(f"backup {os.path.basename(dest)} {os.path.getsize(dest)} bytes")


if __name__ == "__main__":
    main()
