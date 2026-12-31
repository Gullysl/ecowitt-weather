import Foundation
import WidgetKit

enum WidgetBridge {
    static func publish(current: Current?, forecast: Forecast?, stats: StationStats?) {
        guard let current else { return }
        let units = Units.saved()
        let conditionKey = CurrentWeather.condition(current: current, forecast: forecast)
        let temps = forecast?.hours.prefix(24).map(\.temp) ?? []
        let highLow = temps.isEmpty ? "" : "H \(units.tempC(temps.max())) · L \(units.tempC(temps.min()))"
        let rain: String
        if let f = forecast, let window = Explainer.rainWindow(f.hours) {
            let wintry = f.hours.contains {
                ($0.condition == "snowy" || $0.condition == "snowy-rainy") && $0.precip_prob >= 40
            }
            rain = "\(wintry ? "Snow" : "Rain") \(clock(window.start.target_ts))–\(clock(window.end.target_ts))"
        } else {
            rain = "No rain likely in 24 h"
        }
        let status = stationStatus(current: current, stats: stats)
        WidgetSnapshot(
            updated: Date().timeIntervalSince1970,
            temperature: units.tempF(current.temp_out_f),
            temperatureC: current.temp_out_f.map { ($0 - 32) * 5 / 9 },
            feelsLike: "Feels like \(units.tempF(current.feels_f))",
            condition: Condition.label(conditionKey),
            conditionKey: conditionKey,
            symbol: Condition.symbol(conditionKey),
            highLow: highLow,
            rain: rain,
            station: status.text,
            stationLevel: status.level,
            trend: forecast.map { Array($0.hours.prefix(12).map(\.temp)) },
            latitude: Sun.latitude,
            longitude: Sun.longitude
        ).save()
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static func stationStatus(current: Current, stats: StationStats?) -> (text: String, level: String) {
        let age = Int(Date().timeIntervalSince1970) - current.ts
        if age > 15 * 60 { return ("Station offline for \(age / 60) min", "offline") }
        let battery = current.battery_console ?? stats?.battery_console
        if let battery, battery < 4.0 { return ("Console battery low", "warn") }
        return ("Station live", "ok")
    }

    private static func clock(_ ts: Int) -> String {
        let f = DateFormatter()
        f.locale = AppLanguage.saved.locale
        f.timeStyle = .short
        f.dateStyle = .none
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }
}
