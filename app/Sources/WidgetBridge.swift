import Foundation
import WidgetKit

enum WidgetBridge {
    static func publish(current: Current?, forecast: Forecast?, stats: StationStats?) {
        guard let current else { return }
        let units = Units.saved()
        let condition = forecast?.hours.first?.condition ?? "cloudy"
        let temps = forecast?.hours.prefix(24).map(\.temp) ?? []
        let highLow = temps.isEmpty ? "" : "H \(units.tempC(temps.max())) · L \(units.tempC(temps.min()))"
        let rain: String
        if let f = forecast, let window = Explainer.rainWindow(f.hours) {
            rain = "Rain \(clock(window.start.target_ts))–\(clock(window.end.target_ts))"
        } else {
            rain = "No rain likely in 24 h"
        }
        let station = stationText(current: current, stats: stats)
        WidgetSnapshot(
            updated: Date().timeIntervalSince1970,
            temperature: units.tempF(current.temp_out_f),
            feelsLike: "Feels like \(units.tempF(current.feels_f))",
            condition: Condition.label(condition),
            symbol: Condition.symbol(condition),
            highLow: highLow,
            rain: rain,
            station: station
        ).save()
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static func stationText(current: Current, stats: StationStats?) -> String {
        let age = Int(Date().timeIntervalSince1970) - current.ts
        if age > 15 * 60 { return "Station offline for \(age / 60) min" }
        let battery = current.battery_console ?? stats?.battery_console
        if let battery, battery < 4.0 { return "Console battery low" }
        return "Station live"
    }

    private static func clock(_ ts: Int) -> String {
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }
}
