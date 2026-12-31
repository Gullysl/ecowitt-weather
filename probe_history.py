import json
import urllib.parse
import urllib.request
import datetime

from logger import ENV_PATH, load_env

env = load_env(ENV_PATH)
now = datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None)
params = urllib.parse.urlencode({
    "application_key": env["ECOWITT_APPLICATION_KEY"],
    "api_key": env["ECOWITT_API_KEY"],
    "mac": env["ECOWITT_MAC"],
    "start_date": (now - datetime.timedelta(days=3)).strftime("%Y-%m-%d %H:%M:%S"),
    "end_date": now.strftime("%Y-%m-%d %H:%M:%S"),
    "cycle_type": "30min",
    "call_back": "outdoor,indoor,pressure,wind,solar_and_uvi,rainfall",
})
d = json.load(urllib.request.urlopen("https://api.ecowitt.net/api/v3/device/history?" + params))
print("code", d.get("code"), d.get("msg"))
for g, v in d.get("data", {}).items():
    if isinstance(v, dict):
        print(g, "->", {k: (type(x).__name__, (list(x.keys())[:4] if isinstance(x, dict) else str(x)[:120])) for k, x in v.items()})
    else:
        print(g, type(v).__name__, str(v)[:200])
