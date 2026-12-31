# Changelog

Versions are listed newest first. Only versions with a recorded build number are listed; earlier
builds were not kept, so they cannot be rebuilt.

## 1.4.23 (build 51)
- Fixed the rain-timing line showing "40%%" instead of "40%", and tidied French percent spacing in the rain wording.

## 1.4.22 (build 50)
- Backgrounds now match the weather much more closely: cloudy nights are dark charcoal-navy with no stars (no more grey daylight look), partly cloudy nights show only a few stars, and clear nights keep the full starfield.
- Clear/cloudy/rain/pouring/snow/sleet/fog/exceptional conditions each get their own day, dawn and dusk palette, including dark storm greys and bright icy snow tones.
- No sun visuals are drawn; clear days remain simply blue.
- Night conditions during dry spells now use "cloudy" when rain/snow is expected next hour instead of showing stars.

## 1.4.21 (build 49)
- Daily summary now uses natural season phrasing for every season: "A cold winter’s day", "A mild spring day", "A warm summer’s day", "An autumn day", with matching French.
- Fixed long weekday names wrapping in the 3-day forecast: day column widened and kept to one line with a minimum scale, and other columns tightened so it fits smaller phones.

## 1.4.20 (build 48)
- Fixed English setting on a French phone: the app now explicitly resolves English instead of falling back to the phone's French bundle, and all remaining SwiftUI literals, navigation titles, Labels, Picker/Toggle/Section/LabeledContent items and date formatters follow the in-app language.
- Background rain and snow intensity now follows the station's actual rain rate: drizzle is sparse and light, heavy rain is dense and faster, and snow scales the same way.
- Added missing French translations for forecast section labels and guide text.

## 1.4.19 (build 47)
- Credited the forecast model: Local Weather Forecast by Leonard Pitzu and contributors (MIT), shown in Settings, the forecast guide and "How it was made", plus README/third-party notices.
- Open-Meteo benchmark now shows its collection status in the accuracy card even before any hours are scored: forecast hours saved and scored-hour count, with a clear note that it never feeds the forecast.

## Unreleased
- Repository open-source cleanup: MIT LICENSE, README, CONTRIBUTING, CODE_OF_CONDUCT, SECURITY, THIRD_PARTY_NOTICES, .editorconfig, GitHub Actions syntax CI, secret-safe `.deploy.env` for releases, fixed `probe_history.py` to use the shared env loader, removed generated build artifacts from the working tree.

## Server (Pi), not an app release
- Daily self-correction is now actually called: every hourly issue verifies yesterday's finished day and learns high/low/wet-day biases for 1 and 2 days ahead (plus 3-day outlook via the daily models). Previously hourly verification ran but daily verification was never invoked.
- Forecast temperature correction learns fast at first (rate 0.3, easing to the tuned 0.01 over two weeks of verified hours). Offline replay of the verified forecasts gave a mean error of about 1.0 °C against 1.8 °C before, with the same bounds as before.

## 1.4.18 (build 46)
- Fixed the graph tooltip/axis labels showing a literal `.(decimals)f` instead of the formatted value after tapping a graph.

## 1.4.17 (build 45)
- Graphs are now interactive like Apple's weather/health charts: pinch to zoom the time axis, drag to pan while zoomed, tap or drag to inspect a point, and a Reset zoom control appears when zoomed.
- The vertical axis automatically re-fits the visible data, so station pressure shows its shape and a strong wind event expands the scale without clipping.
- History charts now have an expand button that opens a larger, fully interactive sheet with a selected-value header.
- Forecast vs measured also shows the selected time's forecast and measured values, and uses the same pinch/pan/tap interaction.
- French translations for the new chart wording.

## 1.4.16 (build 44)
- Forecast vs measured chart now has Temperature / Wind / Pressure selector, using station pressure when that is selected.
- Both Forecast vs measured and History charts auto-zoom their vertical axis to the data, with room for spikes, so station pressure shows its shape and a strong wind event still fits.
- App and API carry wind and pressure forecast/measured pairs for the verification chart.
- French translations for the new chart wording.

## 1.4.15 (build 43)
- Accuracy now also verifies wind speed, humidity, pressure, daily high/low and rain amount, alongside temperature and rain-or-not.
- Added an Open-Meteo external benchmark: the Pi stores its forecast for the same hours and scores it against the station, but never feeds it into the local forecast.
- Added automatic rain probability calibration: once 100 finished hours have been scored, the station applies a smoothed, monotonic calibration curve to hourly rain probabilities. The accuracy card shows how many hours until it starts.
- Forecast tab summary now states the strongest wind expected in the next 24 hours.
- Added daily SQLite database backups on the Pi (30 kept, including forecast state) with a systemd timer.
- French translations for the new accuracy and wind wording.

## 1.4.14 (build 42)
- Rain chart x-axis labels now start at the leftmost forecast/rain hour and step every 3 hours from there, instead of snapping to midnight (which left the first bars unlabelled and made 00 look oddly placed).

## 1.4.13 (build 41)
- Rain charts now label the x-axis every 3 hours instead of every 6.
- Rain accuracy now shows both likely (50%+) and unlikely (<50%) hours with checked-hour counts, what counts as a wet hour, and a plain-English verdict on whether the forecast is separating wet from dry hours yet.
- French translations for the new rain accuracy wording.

## 1.4.12 (build 40)
- Forecast rain-chance bars now keep the x-axis labels inside the card with extra room at both ends and clean 24-hour labels; the 24-hour rain chart uses the same treatment.
- Alerts: "Rain imminent" now warns only in the hour before rain arrives (when it is not already raining), with the expected time. The old "Rain starting" alert is off by default and switched off for existing installs.
- Faster live updates: the app now checks the current reading every 15 seconds and refreshes the heavier data every 2 minutes; the Pi logger polls every 30 seconds so minutes are no longer skipped.

## 1.4.11 (build 39)
- Accuracy now scores only forecasts from the current method (versioned from 30 Dec 2026), so pre-blend forecasts no longer drag the short-range score down. The Forecast vs measured chart is cleaned up the same way.
- Rain wording now makes the difference clear: daily percentages are the chance of rain at some point during the day, while hourly bars show the chance in one hour.
- French translations for the new accuracy and rain wording.

## 1.4.10 (build 38)
- Cleaner rain charts: the 24-hour rain card now draws one consistent bar per hour (peak rate in that hour) instead of 5-minute slivers, and both rain bar charts use evenly sized rounded bars with a softer fill and less cluttered axes.
- French translation for the updated rain chart caption.

## 1.4.9 (build 37)
- New Weather records card in History showing all-time highs and lows (temperature, humidity, pressure, wind and gust, daily rain and rain rate, UV and solar, indoors) with the date and time each was set.
- Tapping into any variable (Temperature, Wind, Pressure, Humidity, Rain, UV & Solar, Indoor) now shows its records for the selected range, updating with the 1D/1W/1M/1Y/All picker.
- New server endpoint `/api/records?range=all` (or 1d/7d/30d/1y) returns each record with its timestamp.
- French translations for the new records labels.

## 1.4.8 (build 36)
- New Snow alert: fires when snow or sleet is falling at the station now, or when the latest forecast puts snow/sleet at or above the chosen chance threshold (default 50%) in the next 24 hours. It gets through quiet hours like Frost, has a 6-hour cooldown, and can be changed or turned off in Alerts.
- Morning summary says "Snow likely from…" when the expected precipitation is wintry.
- French translations for the updated alert notes.

## 1.4.7 (build 35)
- Snow and sleet now show at the station right now too: when rain is falling, the current condition uses the wet-bulb temperature to say Rain, Sleet or Snow (instead of always Rain), with the snow background animation and widget label.
- The 24-hour forecast summary now calls out snow or sleet when the likely precipitation hours are wintry, and mentions possible thunder and fog hours.
- French translations for the new snow, sleet, thunder and fog lines.

## 1.4.6 (build 34)
- Forecast accuracy: the first hours now lean on the station's current temperature ("same as now") and give the models more weight as time goes on, reaching full weight after 24 hours. On the first 32 hours of data this cut the 1–3 h error from 0.78 °C to 0.34 °C.
- Forecast hours are now issued on the whole hour (not a few minutes past), so each hour matches the lead time it was trained on and forecast times show clean on-the-hour values.
- Rain accuracy now counts a wet hour as at least 0.2 mm of rain in the hour (the same definition the models are trained on) instead of any single drizzly minute, counts each finished hour once from the freshest forecast, and ignores hours with too few readings. The misleading rain percentage drops from 41% to a small, meaningful sample.
- "How it was made" method explains the early-hour weighting; French translation added.
- Home screen tiles: all six tiles are now exactly the same size, with a fixed icon frame, so the Pressure bubble matches the others.

## 1.4.5 (build 33)
- Pressure is shown at the station by default (the reading as measured, not adjusted to sea level). Settings > Units has a new "Pressure shows" choice to switch back to sea level. Pressure insights, charts and thresholds follow the choice.
- The current condition on the Home screen, the sky background and the widget now come from the station's readings, so rain forecast for the next hour no longer says it is raining now. Rain from the next hour is only used for cloud and fog.
- Removed the drawn sun from the animated sky background; daytime still has the sky gradient.
- Faster updates: the app polls every 30 seconds instead of 60, refreshes all endpoints in parallel, and checks for app updates in the background so it no longer delays the first reading.
- Rain detail page: new top card showing whether it is raining now and a 24-hour rain-rate bar chart. Bars only appear for periods when rain was actually falling.
- French translations for condition names, the new pressure labels and the rain card.
- Server: `/api/current` and `/api/status` include `qnh_factor` (the station's sea-level reduction factor) so the app can show station pressure.

## 1.4.4 (build 32)
- Fixes the accuracy ranges on the "How this forecast was made" page, which came out empty in 1.4.3.

## 1.4.3 (build 31)
- Forecast screen: new "How this forecast was made" page showing the current inputs, what the station has learned, the model value, correction and final value for each hour, recent accuracy and a plain-English method.
- Server stores each hour's raw model temperature and correction, and serves them from `/api/forecast/explain`.
- Page titles on Home, Station, metric details and the new page now follow the chosen language.

## 1.4.2 (build 30)
- The day summary starts with a capital letter in both English and French.

## 1.4.1 (build 29)
- Settings has a Language section: Phone language, English or Français. The change applies across the app straight away.
- Home and Forecast explanations, the Insight guide and the summary line are translated to French.
- Still English for now: alert messages, notifications, the widget and compass directions on some screens.

## 1.4.0 (build 28)
- French: all screen text, buttons and settings are in French when the iPhone is set to French.
- French Siri phrases: "Demande à Weather la température à la maison" and "Demande à Weather un résumé de la météo".
- Not yet translated: the explanations, the guide, alert messages and notifications (still English).
- Strings are kept in `app/Resources/Localizable.xcstrings`; Siri phrases in `app/Resources/<lang>.lproj/AppShortcuts.strings`.

## 1.3.14 (build 27)
- Siri phrases now start with "Ask Weather", so Apple's Weather app doesn't answer them. For example: "Ask Weather for the temperature at home".

## 1.3.13 (build 26)
- Siri shortcuts say what went wrong in plain words: a message when the server isn't set up, and when the station can't be reached.
- Release steps are in `app/tools/release.sh`.

## 1.3.12 (build 25)
- Widget night sky is a lighter navy, so it no longer looks black.
- Widget shows "Updated X min ago" in grey when the data is more than 30 minutes old, instead of a status that looks live.

## 1.3.11 (build 24)
- Widgets redesigned. The sky colour follows the sun at the station, as in the app, and updates through the day.
- Medium widget shows the next 12 hours as a temperature trend, with rain timing and station status.
- Lock Screen circular widget shows the temperature on a gauge.
- Status dot shows green (live), orange (console battery low) or red (station offline).
- Widget gallery preview shows sample readings.
- Sun and sky colour code moved to `app/Shared` so the widget and app use the same calculation.

## 1.3.10 (build 23)
- Widget fix: the widget's Info.plist was generated without its `NSExtension` entry, so iOS never
  registered the widget. The properties are now defined in `app/project.yml`.

## 1.3.9 (build 22)
- The station's location (latitude, longitude, elevation) now lives in `keys.env` on the Pi, not in the code.
  The app reads it from the server, so sunrise, sunset and day/night follow your station.
- Initial public release.

## 1.3.8 (build 21)
- Removed the weather-network sharing feature (not available in our region).
- Fixed the widget gallery entry: the app and widget are sandboxed and carry the App Group entitlement.
- Lock Screen widgets (inline, circular, rectangular) added.
- Daily outlook settings: rain timing and frost warning options, and a preview button.
- Server status section in Settings (reading age, forecast age, Pi disk, load, uptime).
- Forecast vs measured chart, rain timing card, daily summary and records on History.
- Sunrise and sunset card on Home.
- Battery alerts for console voltage and outdoor array.
- Siri shortcuts: "What's the temperature in Weather" and "How's the weather in Weather".

## 1.3.7 (build 20)
- Met Office WOW removed from the sharing options (the service is closing).
- Weather Underground rain field corrected to the hourly rate.

## 1.3.6 (build 19)
- Widget sandbox and App Group entitlements; Lock Screen widget sizes.
- Daily outlook options and sharing status.

## 1.3.5 (build 18)
- Home screen widget, Siri shortcuts, daily outlook notification, sunrise and sunset, rain timing,
  battery alerts, server status on the Pi.

## 1.3.4 (build 17)
- Forecast accuracy compared with a "same as now" baseline; Home pressure trend uses the 24-hour window.
- Station data coverage uses logged readings.

## 1.3.3 (build 16)
- Station health graphs (console battery, outdoor array flag, solar, UV).
- Alert defaults reviewed: per-alert cooldowns, rain and pressure windows use the 24-hour series.

## 1.3.2 (build 15)
- Pull-to-refresh no longer shows "Request cancelled"; cached data shown on launch.
- Night sky stays dark regardless of the forecast.

## 1.3.1 (build 14)
- Station screen with console battery and solar panel; night-sky fix.

## Earlier
- Forecast model (local, on the Pi), alert engine and notifications, sky and wind visuals, history charts.
