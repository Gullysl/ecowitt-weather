import Foundation

enum AlertKind: String, Codable, CaseIterable, Identifiable {
    case frost, snow, heat, wind, heavyRain, rainSoon, rainStarting, pressureDrop, stationOffline, consoleBattery, arrayBattery

    var id: String { rawValue }

    var title: String {
        switch self {
        case .frost: return L10n.tr("Frost")
        case .snow: return L10n.tr("Snow likely")
        case .heat: return L10n.tr("Heat")
        case .wind: return L10n.tr("Strong wind")
        case .heavyRain: return L10n.tr("Heavy rain")
        case .rainSoon: return L10n.tr("Rain imminent")
        case .rainStarting: return L10n.tr("Rain starting")
        case .pressureDrop: return L10n.tr("Pressure falling fast")
        case .stationOffline: return L10n.tr("Station offline")
        case .consoleBattery: return L10n.tr("Console battery low")
        case .arrayBattery: return L10n.tr("Outdoor array battery low")
        }
    }

    var icon: String {
        switch self {
        case .frost: return "snowflake"
        case .snow: return "cloud.snow.fill"
        case .heat: return "sun.max.fill"
        case .wind: return "wind"
        case .heavyRain: return "cloud.heavyrain.fill"
        case .rainSoon: return "cloud.rain"
        case .rainStarting: return "cloud.drizzle.fill"
        case .pressureDrop: return "gauge.medium"
        case .stationOffline: return "antenna.radiowaves.left.and.right.slash"
        case .consoleBattery: return "battery.25"
        case .arrayBattery: return "battery.0"
        }
    }

    /// Frost and snow alerts are always allowed through quiet hours.
    var urgent: Bool { self == .frost || self == .snow }

    /// Thresholds are stored in canonical units: °C, mph, in/h, inHg, percent, minutes.
    var defaultThreshold: Double {
        switch self {
        case .frost: return 1
        case .snow: return 50
        case .heat: return 30
        case .wind: return 30
        case .heavyRain: return 0.2
        case .rainSoon: return 60
        case .rainStarting: return 0
        case .pressureDrop: return 0.1
        case .stationOffline: return 15
        case .consoleBattery: return 4.0
        case .arrayBattery: return 0.5
        }
    }

    /// How long before the same alert can fire again. Tuned per kind rather than one blanket value.
    var defaultCooldownHours: Int {
        switch self {
        case .frost: return 12
        case .snow: return 6
        case .heat: return 12
        case .wind: return 3
        case .heavyRain: return 3
        case .rainSoon: return 3
        case .rainStarting: return 1
        case .pressureDrop: return 6
        case .stationOffline: return 6
        case .consoleBattery: return 24
        case .arrayBattery: return 24
        }
    }

    var thresholdUnit: ThresholdUnit {
        switch self {
        case .frost, .heat: return .temperature
        case .snow: return .percent
        case .wind: return .wind
        case .heavyRain: return .rain
        case .pressureDrop: return .pressure
        case .rainSoon: return .percent
        case .rainStarting: return .none
        case .stationOffline: return .minutes
        case .consoleBattery: return .volts
        case .arrayBattery: return .none
        }
    }
}

enum ThresholdUnit {
    case temperature, wind, rain, pressure, percent, minutes, volts, none
}

struct AlertRule: Codable, Identifiable, Equatable {
    var kind: AlertKind
    var enabled: Bool
    var threshold: Double
    var cooldownHours: Int

    var id: AlertKind { kind }
}

struct QuietHours: Codable, Equatable {
    var enabled: Bool
    var startHour: Int
    var endHour: Int

    func contains(_ date: Date, calendar: Calendar = .current) -> Bool {
        guard enabled else { return false }
        let hour = calendar.component(.hour, from: date)
        if startHour == endHour { return false }
        if startHour < endHour {
            return hour >= startHour && hour < endHour
        }
        return hour >= startHour || hour < endHour
    }
}

struct AlertSettings: Codable, Equatable {
    var rules: [AlertRule]
    var quiet: QuietHours

    static var `default`: AlertSettings {
        AlertSettings(
            rules: AlertKind.allCases.map {
                AlertRule(kind: $0, enabled: $0 != .rainStarting, threshold: $0.defaultThreshold, cooldownHours: $0.defaultCooldownHours)
            },
            quiet: QuietHours(enabled: true, startHour: 22, endHour: 7)
        )
    }
}

struct AlertEvent {
    let kind: AlertKind
    let message: String
}

enum AlertStore {
    private static let settingsKey = "alertSettings"
    private static let firedKey = "alertLastFired"
    private static let versionKey = "alertSettingsVersion"
    private static let currentVersion = 2

    static func load() -> AlertSettings {
        guard let data = UserDefaults.standard.data(forKey: settingsKey),
              let decoded = try? JSONDecoder().decode(AlertSettings.self, from: data) else {
            return .default
        }
        // Keep any new alert kinds that weren't in the saved settings.
        var rules = decoded.rules
        for kind in AlertKind.allCases where !rules.contains(where: { $0.kind == kind }) {
            rules.append(AlertRule(kind: kind, enabled: kind != .rainStarting, threshold: kind.defaultThreshold, cooldownHours: kind.defaultCooldownHours))
        }
        // Once only: turn off the old "rain has started" alert; rain imminent replaces it.
        if UserDefaults.standard.integer(forKey: versionKey) < currentVersion {
            if let i = rules.firstIndex(where: { $0.kind == .rainStarting }) {
                rules[i].enabled = false
            }
            let migrated = AlertSettings(rules: rules, quiet: decoded.quiet)
            save(migrated)
            return migrated
        }
        return AlertSettings(rules: rules, quiet: decoded.quiet)
    }

    static func save(_ settings: AlertSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: settingsKey)
        }
        UserDefaults.standard.set(currentVersion, forKey: versionKey)
    }

    static func lastFired(_ kind: AlertKind) -> Date? {
        let dict = UserDefaults.standard.dictionary(forKey: firedKey) as? [String: Double] ?? [:]
        return dict[kind.rawValue].map { Date(timeIntervalSince1970: $0) }
    }

    static func markFired(_ kind: AlertKind, at date: Date = Date()) {
        var dict = UserDefaults.standard.dictionary(forKey: firedKey) as? [String: Double] ?? [:]
        dict[kind.rawValue] = date.timeIntervalSince1970
        UserDefaults.standard.set(dict, forKey: firedKey)
    }
}

enum AlertEngine {
    /// Works out which alerts should fire now, respecting enable flags, cooldowns and quiet hours.
    static func evaluate(current: Current, history: History?, forecast: Forecast?, settings: AlertSettings, now: Date = Date()) -> [AlertEvent] {
        var events: [AlertEvent] = []
        let rule = { (kind: AlertKind) -> AlertRule? in settings.rules.first { $0.kind == kind && $0.enabled } }

        func fire(_ kind: AlertKind, _ message: String) {
            guard let r = rule(kind) else { return }
            if let last = AlertStore.lastFired(kind), now.timeIntervalSince(last) < Double(r.cooldownHours) * 3600 { return }
            if settings.quiet.contains(now) && !kind.urgent { return }
            events.append(AlertEvent(kind: kind, message: message))
        }

        if let temp = current.temp_out_f {
            let c = (temp - 32) * 5 / 9
            if let r = rule(.frost), c <= r.threshold {
                fire(.frost, "Outdoor temperature \(String(format: "%.1f", c))°C. Protect plants from frost.")
            }
            if let r = rule(.heat), c >= r.threshold {
                fire(.heat, "Outdoor temperature \(String(format: "%.1f", c))°C.")
            }
        }
        if let gust = current.gust_mph, let r = rule(.wind), gust >= r.threshold {
            fire(.wind, "Gusts of \(String(format: "%.0f", gust)) mph.")
        }
        if let rate = current.rain_rate, let r = rule(.heavyRain), rate >= r.threshold {
            fire(.heavyRain, "Rain at \(String(format: "%.2f", rate)) in/h.")
        }
        let nowTs = Int(now.timeIntervalSince1970)
        // Rain imminent: only before rain arrives, and only for the next hour.
        if let f = forecast, let r = rule(.rainSoon), let issued = f.issued, issued > nowTs - 2 * 3600,
           (current.rain_rate ?? 0) <= 0,
           let next = f.hours.first(where: { $0.target_ts > nowTs }),
           next.target_ts <= nowTs + 5400,
           Double(next.precip_prob) >= r.threshold {
            fire(.rainSoon, "Rain likely around \(clock(next.target_ts)). Chance \(next.precip_prob)%.")
        }
        if let r = rule(.snow) {
            var message: String?
            // Snow or sleet falling at the station right now.
            if let rate = current.rain_rate, rate > 0,
               let tF = current.temp_out_f, let humidity = current.hum_out {
                let wb = CurrentWeather.wetBulb(celsius: (tF - 32) * 5 / 9, humidity: humidity)
                if wb <= 1 {
                    message = wb <= -2 ? "Snow is falling now." : "Sleet or snow is falling now."
                }
            }
            // Or coming up in the next 24 hours from the latest forecast.
            if message == nil, let f = forecast, let issued = f.issued, issued > nowTs - 6 * 3600 {
                let upcoming = f.hours.filter {
                    $0.target_ts > nowTs && $0.target_ts <= nowTs + 24 * 3600
                        && ($0.condition == "snowy" || $0.condition == "snowy-rainy")
                }
                if let peak = upcoming.max(by: { $0.precip_prob < $1.precip_prob }),
                   Double(peak.precip_prob) >= r.threshold {
                    let allSleet = upcoming.allSatisfy { $0.condition == "snowy-rainy" }
                    let what = allSleet ? "Sleet or snow" : "Snow"
                    message = "\(what) likely around \(clock(peak.target_ts)). Chance \(peak.precip_prob)%."
                }
            }
            if let message { fire(.snow, message) }
        }
        if let h = history, let r = rule(.rainStarting) {
            let rates = h.points.compactMap { p -> (Int, Double)? in
                guard let v = p.metrics["rain_rate"]?.avg else { return nil }
                return (p.t, v)
            }
            if let last = rates.last, last.0 >= current.ts - 1800, rates.count >= 2,
               last.1 > r.threshold, rates.dropLast().suffix(3).allSatisfy({ $0.1 <= r.threshold }) {
                fire(.rainStarting, "Rain has just started.")
            }
        }
        if let h = history, let r = rule(.pressureDrop) {
            let points = h.points.compactMap { p -> (Int, Double)? in
                guard let v = p.metrics["pressure_inhg"]?.avg else { return nil }
                return (p.t, v)
            }
            if let latest = points.last, latest.0 >= current.ts - 1800,
               let past = points.min(by: { abs($0.0 - (latest.0 - 10800)) < abs($1.0 - (latest.0 - 10800)) }),
               past.0 <= latest.0 - 7200, past.0 >= latest.0 - 10800, past.1 - latest.1 >= r.threshold {
                fire(.pressureDrop, "Pressure down \(String(format: "%.2f", past.1 - latest.1)) inHg in 3 hours.")
            }
        }
        if let v = current.battery_console, let r = rule(.consoleBattery), v < r.threshold {
            fire(.consoleBattery, String(format: "Console battery is %.2f V. Change or charge the backup battery soon.", v))
        }
        if let a = current.battery_array, let r = rule(.arrayBattery), a >= r.threshold {
            fire(.arrayBattery, "The outdoor sensor array reports low batteries. Rain, wind and temperature readings may stop soon.")
        }
        if let r = rule(.stationOffline) {
            let age = now.timeIntervalSince1970 - Double(current.ts)
            if age > r.threshold * 60 {
                fire(.stationOffline, "No readings from the station for \(Int(age / 60)) minutes.")
            }
        }
        return events
    }

    private static func clock(_ ts: Int) -> String {
        let f = DateFormatter()
        f.locale = AppLanguage.saved.locale
        f.timeStyle = .short
        f.dateStyle = .none
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }
}
