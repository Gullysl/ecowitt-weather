# Ecowitt Weather

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

A personal weather station stack for an **Ecowitt WS3900A**: a Raspberry Pi logger, local
statistical forecaster, authenticated API and an iPhone app with widgets and Siri shortcuts.
The forecast is built from the station's own observations and historical airport-trained
statistical models — it does **not** use an external weather model as input. Open-Meteo is
only stored separately and scored against the station as an optional benchmark.

## Features

- **Logging:** polls the Ecowitt cloud API every 30 seconds and stores one reading per minute in SQLite.
- **Local forecast:** 24 hourly leads and 3 daily leads, with early-hour persistence blending,
  bounded station self-correction, snow/sleet wet-bulb typing, frost/snow/rain alerts and an
  "imminent rain" warning for the next hour.
- **Accuracy that checks itself:** scores temperature, wind, humidity, pressure, daily high/low,
  rain-or-not and rain amount against the station. Only forecasts from the current method version
  are scored. Open-Meteo benchmark scores are kept separate and never feed the forecast.
- **Rain calibration:** once 100 finished hours have been scored, hourly rain probabilities are
  calibrated with a smoothed, monotonic curve learned at the station.
- **iOS app:** iOS 16+, SwiftUI, Apple-style dark frosted UI, interactive pinch/zoom/pan charts,
  history records, pressure reference (station or sea-level), widget, alerts and Siri shortcuts.
- **Operations:** systemd services, daily SQLite backups with a 30-copy rotation, and an
  authenticated API intended to sit behind a Cloudflare Tunnel or similar reverse proxy.

## Repository layout

| Path | What it is |
| --- | --- |
| `logger.py` | Polls Ecowitt cloud and stores readings in `weather.db`. |
| `forecaster.py` | Runs hourly, issues the local forecast, verifies past forecasts, stores the Open-Meteo benchmark and saves state. |
| `api.py` | HTTP API on the Pi: current, history, forecast, explain, accuracy, verify, daily, records, status, app manifest and IPA. |
| `forecast/local_forecast/` | Local forecast model ported from [homeassistant_local_forecast](https://github.com/leonardpitzu/homeassistant_local_forecast) by Leonard Pitzu and contributors (MIT). |
| `vendor/homeassistant_local_forecast/` | Upstream reference copy (MIT, commit `3165b7e`). |
| `backup.py` + `ecowitt-backup.*` | Consistent SQLite/state backup and daily systemd timer. |
| `auto_update.py` + `ecowitt-update.*` | Every 5 minutes, fast-forwards a Pi git checkout and restarts affected services. |
| `backfill.py`, `probe_history.py` | Optional history import and Ecowitt API probe utilities. |
| `ecowitt-*.service`, `ecowitt-*.timer` | systemd units for the Pi. |
| `app/` | iOS app, widget extension and shared code (XcodeGen project). |
| `tests/api_contract.py` | Checks API responses have the fields the iOS models decode. |
| `keys.env.example` | Required Pi settings; copy to `keys.env` and fill in. |
| `.deploy.env.example` | Optional local release target settings for `app/tools/release.sh`. |

## Requirements

**Pi / server**
- Linux with Python **3.11+** and SQLite (standard library only; no pip packages required).
- systemd for the service units.
- Ecowitt API credentials and an Ecowitt station.
- Optional: Cloudflare Tunnel (or another authenticated reverse proxy) to reach the API from the phone.
- Outbound HTTPS is needed for Ecowitt and the optional Open-Meteo benchmark; no API key is needed for Open-Meteo.

**iOS app**
- macOS with Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).
- iOS 16 or later device. The app is packaged as an unsigned/signed IPA for TrollStore/sideloading;
  it is not distributed on the App Store.
- No third-party Swift packages; uses SwiftUI, Charts, WidgetKit, App Intents and SF Symbols.

## Pi setup

1. Clone the repository on the Pi so it can auto-update:
   ```sh
   git clone https://github.com/Gullysl/ecowitt-weather.git /home/pi/ecowitt-logger
   ```
   Or copy the files manually and adjust paths/`User=` in the units for your own setup.
2. Create `keys.env` from `keys.env.example` (mode `600`) with:
   - `ECOWITT_APPLICATION_KEY`, `ECOWITT_API_KEY`, `ECOWITT_MAC`
   - `WEATHER_TOKEN` — random token the app sends as `X-Token`
   - `STATION_LAT`, `STATION_LON`, `STATION_ELEV_M` — used for the forecast, sunrise/sunset and pressure scaling
3. Install and enable the units:
   ```sh
   sudo cp ecowitt-*.service ecowitt-*.timer /etc/systemd/system/
   sudo systemctl daemon-reload
   sudo systemctl enable --now ecowitt-logger ecowitt-api ecowitt-forecast ecowitt-backup.timer ecowitt-update.timer
   ```
4. Expose `http://127.0.0.1:8099` through your tunnel/proxy. The API binds to localhost only.
5. Optional: copy an app IPA and `version.json` into `app/` on the Pi so the in-app update banner works (the release script does this for you).

### Automatic updates from git

`ecowitt-update.timer` runs `auto_update.py` every 5 minutes as root. It:
- fetches `origin/master` (set `ECOWITT_BRANCH` to change) and only **fast-forwards**;
- refuses to overwrite dirty tracked files (`keys.env`, `weather.db`, `forecast_state.json`, backups, the app IPA and `version.json` are ignored and never touched);
- copies changed systemd unit files into `/etc/systemd/system`, reloads systemd, and restarts only the weather services affected by the changed files (logger, API or forecaster);
- stays silent when already up to date.

If you do not want automatic updates, simply do not enable `ecowitt-update.timer`. Check `journalctl -u ecowitt-update.service` to see pull results or any skipped update.

## Building the iOS app

```sh
cd app
xcodegen generate
xcodebuild -project EcowittWeather.xcodeproj -scheme EcowittWeather -sdk iphoneos \
  -configuration Release -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
```

Then sign the widget and app with their entitlements and package the IPA:

```sh
APP=build/Build/Products/Release-iphoneos/Weather.app
codesign --force --sign - --timestamp=none --entitlements WidgetExtension/Widget.entitlements "$APP/PlugIns/WeatherWidget.appex"
codesign --force --sign - --timestamp=none --entitlements Resources/Weather.entitlements "$APP"
mkdir Payload && cp -R "$APP" Payload/ && zip -qr EcowittWeather.ipa Payload && rm -rf Payload
```

Bump `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `app/project.yml` (both targets).
`app/version.json` is a generated deployment artifact (git-ignored); `app/tools/release.sh` writes it
and uploads it with the IPA to the Pi.

For releasing to a Pi and GitHub, copy `.deploy.env.example` to `.deploy.env` (ignored by git) with
your Pi host/key and GitHub `owner/repo`, then run `app/tools/release.sh VERSION BUILD "Notes"`.
The script builds, signs, uploads the IPA/version to the Pi, commits/tags, pushes and creates a GitHub release.

## Tests and CI

```sh
# Offline checks and unit tests (also run by GitHub Actions CI)
python3 -m compileall -q api.py forecaster.py logger.py backup.py backfill.py probe_history.py auto_update.py forecast/local_forecast
sh -n app/tools/release.sh
PYTHONPATH=forecast python3 -m unittest discover -s tests -p 'test_*.py' -v

# Live API contract test (needs a running server)
WEATHER_URL=https://your-server WEATHER_TOKEN=... python3 tests/api_contract.py
```

Optional iOS UI smoke test (needs an installed iOS Simulator runtime; captures Home, Forecast, History,
Alerts and Settings screenshots and can use a live station via the environment override):

```sh
cd app && xcodegen generate
TEST_RUNNER_WEATHER_URL=https://your-server TEST_RUNNER_WEATHER_TOKEN=... \
xcodebuild test -project EcowittWeather.xcodeproj -scheme EcowittWeather \
  -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO
```

## Forecast method and limitations

- The local model is statistical (gradient-boosted trees trained on years of airport observations),
  corrected online against this station's own verified forecasts. It is strongest for local
  short-range temperature and weakest for rain timing and sharp fronts; it is not a physics model.
- No external weather model is used in the forecast. The Open-Meteo benchmark is stored in a
  separate table and only scored for comparison.
- Accuracy cards score the current method version only. Rain calibration waits for 100 scored
  hours; early sample sizes are shown as provisional.
- Snow/sleet is inferred from surface wet-bulb temperature and rain-gauge catch; snow depth and
  exact snow line are not modelled.
- Interactive graphs support tap/drag inspection, pinch zoom, pan while zoomed and an expand sheet.

## Privacy and security

- Secrets live only on the Pi in `keys.env` (mode `600`) and in the app's settings; they are never committed.
- Station location, live database, backups, build products, IPAs and `.deploy.env` are ignored by git.
- See [SECURITY.md](SECURITY.md) for reporting a vulnerability and revoking credentials.
- App requests authenticate with `X-Token`; keep the API behind your tunnel/proxy and use key-only SSH.

## Contributing

Contributions are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md) and [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).
Please run the checks above and update `CHANGELOG.md` for user-visible changes.

## Credits

The local forecast model is ported from [Local Weather Forecast](https://github.com/leonardpitzu/homeassistant_local_forecast) by **Leonard Pitzu** and contributors, used under the MIT License. Open-Meteo is used only as an external benchmark; weather data by [Open-Meteo.com](https://open-meteo.com/).

## License

MIT — see [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for the vendored
forecast model and Open-Meteo attribution.
