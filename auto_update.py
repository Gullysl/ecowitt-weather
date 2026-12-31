#!/usr/bin/env python3
"""Fast-forward the Pi checkout from git and restart services when code changes.

Designed for a systemd timer (runs as root so it can sync unit files and restart
services), but safe to run manually. It never touches ignored local data:
keys.env, weather.db, forecast_state.json, backups, the app IPA and version.json.

It refuses to overwrite local edits to tracked files and only fast-forwards.
"""
from __future__ import annotations

import fcntl
import os
import pwd
import shutil
import subprocess
import sys
import time

BASE = os.path.dirname(os.path.abspath(__file__))
BRANCH = os.environ.get("ECOWITT_BRANCH", "master")
LOCK_PATH = "/tmp/ecowitt-auto-update.lock"


def log(message: str) -> None:
    print(f"{time.strftime('%Y-%m-%d %H:%M:%S')} {message}", flush=True)


def restarts_for(changed: set[str]) -> set[str]:
    """Services that need restarting for a set of changed repo paths."""
    services: set[str] = set()
    if "logger.py" in changed:
        services.add("ecowitt-logger")
    if "forecaster.py" in changed or any(f.startswith("forecast/") for f in changed):
        services.add("ecowitt-forecast")
    if "api.py" in changed or any(f.startswith("forecast/") for f in changed):
        services.add("ecowitt-api")
    for path in changed:
        if path in ("ecowitt-api.service", "ecowitt-logger.service", "ecowitt-forecast.service"):
            services.add(path[:-len(".service")])
    return services


def changed_units(changed: set[str]) -> set[str]:
    return {f for f in changed if f.startswith("ecowitt-") and f.endswith((".service", ".timer"))}


def main() -> int:
    if not os.path.isdir(os.path.join(BASE, ".git")):
        log("not a git checkout; skipping auto-update (clone the repo to enable it)")
        return 0

    lock = open(LOCK_PATH, "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        log("another update is already running; skipping")
        return 0

    owner = pwd.getpwuid(os.stat(BASE).st_uid).pw_name
    run_opts: dict = {}
    env = dict(os.environ)
    env["GIT_TERMINAL_PROMPT"] = "0"
    if os.geteuid() == 0 and owner != "root":
        run_opts["user"] = owner
        env["HOME"] = pwd.getpwnam(owner).pw_dir

    def run(cmd: list[str], check: bool = True) -> subprocess.CompletedProcess:
        return subprocess.run(cmd, cwd=BASE, env=env, text=True, capture_output=True, check=check, **run_opts)

    def git(*args: str) -> subprocess.CompletedProcess:
        return run(["git", "-C", BASE, *args])

    try:
        git("fetch", "--quiet", "origin", BRANCH)
    except subprocess.CalledProcessError as e:
        log(f"git fetch failed: {(e.stderr or '').strip()}")
        return 1

    old = git("rev-parse", "HEAD").stdout.strip()
    new = git("rev-parse", f"origin/{BRANCH}").stdout.strip()
    if old == new:
        return 0

    dirty = git("status", "--porcelain", "--untracked-files=no").stdout.strip()
    if dirty:
        log("local tracked files have changes; skipping auto-update until they are cleaned up")
        return 0

    try:
        git("merge", "--ff-only", f"origin/{BRANCH}")
    except subprocess.CalledProcessError as e:
        log(f"fast-forward failed: {(e.stderr or '').strip()}")
        return 1

    changed = set(git("diff", "--name-only", old, new).stdout.split())
    log(f"updated {old[:8]}..{new[:8]} ({len(changed)} files changed)")

    units = changed_units(changed)
    if units and os.geteuid() == 0:
        for unit in units:
            shutil.copy2(os.path.join(BASE, unit), os.path.join("/etc/systemd/system", unit))
        run(["systemctl", "daemon-reload"], check=False)
        log(f"synced unit files: {', '.join(sorted(units))}")

    services = restarts_for(changed)
    # A changed unit file may warrant restarting its own service too.
    for unit in units:
        if unit.endswith(".service") and unit != "ecowitt-update.service":
            services.add(unit[:-len(".service")])
    if not services:
        return 0
    if os.geteuid() != 0:
        log(f"not running as root; restart these services manually if needed: {', '.join(sorted(services))}")
        return 0
    for svc in sorted(services):
        result = run(["systemctl", "restart", svc], check=False)
        if result.returncode == 0:
            log(f"restarted {svc}")
        else:
            log(f"restart {svc} failed: {(result.stderr or '').strip()}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
