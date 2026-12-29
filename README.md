# Ecowitt Weather

A personal weather app for an Ecowitt WS3900A station, with a Raspberry Pi that logs readings,
runs a local forecast and serves a small authenticated API. The iPhone app is installed with TrollStore.

## Layout

| Path | What it is |
| --- | --- |
| `logger.py` | Polls the Ecowitt cloud every 60 s and stores readings in `weather.db`. |
| `api.py` | HTTP API on the Pi (behind a Cloudflare Tunnel): current, history, forecast, accuracy, verify, daily, status, app manifest and IPA. |
| `forecaster.py` | Runs hourly, issues the local forecast, and stores it in the database. |
| `forecast/local_forecast/` | The forecast model (ported from `homeassistant_local_forecast`, MIT). |
| `vendor/homeassistant_local_forecast/` | Upstream source kept for reference (github.com/leonardpitzu/homeassistant_local_forecast at commit 3165b7e, MIT). |
| `backfill.py`, `probe_history.py` | One-off utilities for history import and API probing. |
| `*.service` | systemd units for the logger, API and forecaster. |
| `app/` | The iOS app (XcodeGen project), widget extension and shared code. |
| `tests/api_contract.py` | Checks that every API response has the fields the app decodes. |
| `keys.env.example` | Names of the settings the Pi needs. Copy to `keys.env` and fill in. |

## Pi setup

1. Copy the files to `/home/pi/ecowitt-logger/` and create `keys.env` from `keys.env.example`. Set `STATION_LAT`, `STATION_LON` and `STATION_ELEV_M` to where your station is: the forecast, sunrise and sunset use them.
2. Install the units: `sudo cp *.service /etc/systemd/system/ && sudo systemctl daemon-reload`.
3. Enable: `sudo systemctl enable --now ecowitt-logger ecowitt-api ecowitt-forecast`.
4. Put the app package in `app/` (`EcowittWeather.ipa` and `version.json`) so the update banner works.

## Building the app

```
cd app
xcodegen generate
xcodebuild -project EcowittWeather.xcodeproj -scheme EcowittWeather -sdk iphoneos \
  -configuration Release -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
```

Then sign the widget and app with their entitlements and package the IPA:

```
APP=build/Build/Products/Release-iphoneos/Weather.app
codesign --force --sign - --timestamp=none --entitlements WidgetExtension/Widget.entitlements $APP/PlugIns/WeatherWidget.appex
codesign --force --sign - --timestamp=none --entitlements Resources/Weather.entitlements $APP
mkdir Payload && cp -R $APP Payload/ && zip -qr EcowittWeather.ipa Payload && rm -rf Payload
```

Bump `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `app/project.yml` (both targets) and write
`app/version.json` with the same version and build.

## Tests

```
WEATHER_URL=https://your-server WEATHER_TOKEN=... python3 tests/api_contract.py
```

## Notes

- Secrets and location live only on the Pi in `keys.env` and in the app's settings. They are never committed.
- Until the app has fetched the station location, sunrise and sunset use a placeholder (London).
- Only the current build of the IPA is kept; old builds are listed in `CHANGELOG.md` but not stored.
