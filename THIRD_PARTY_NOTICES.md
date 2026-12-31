# Third-party notices

This project is MIT licensed (see `LICENSE`). It includes or derives from the following:

## Local Weather Forecast (homeassistant_local_forecast)

The local statistical forecast in `forecast/local_forecast/` is ported from
[homeassistant_local_forecast](https://github.com/leonardpitzu/homeassistant_local_forecast)
by **Leonard Pitzu** (`@leonardpitzu`) and the Local Weather Forecast Contributors,
licensed under the MIT License. Thank you for making the forecast model open source.

- Upstream snapshot: commit `3165b7e`
- Reference copy: `vendor/homeassistant_local_forecast/`
- License: `vendor/homeassistant_local_forecast/LICENSE` and `forecast/local_forecast/LICENSE.txt`

## Open-Meteo benchmark

The optional external benchmark fetches forecast data from the
[Open-Meteo API](https://open-meteo.com/) and stores it separately from the local forecast.
It is used only to score the local forecast against the station and is never an input to it.

Weather data by [Open-Meteo.com](https://open-meteo.com/) (CC BY 4.0).

## Apple frameworks

The iOS app uses Apple's SwiftUI, Charts, WidgetKit, App Intents and UserNotifications
frameworks and SF Symbols. No Apple copyrighted assets are bundled.
