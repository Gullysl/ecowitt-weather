import Foundation

enum TempUnit: String, CaseIterable, Identifiable {
    case fahrenheit = "°F"
    case celsius = "°C"
    var id: String { rawValue }

    func convert(_ f: Double) -> Double {
        self == .fahrenheit ? f : (f - 32) * 5 / 9
    }
}

enum PressureUnit: String, CaseIterable, Identifiable {
    case inHg, hPa
    var id: String { rawValue }

    func convert(_ inHg: Double) -> Double {
        self == .inHg ? inHg : inHg * 33.8639
    }

    var digits: Int { self == .inHg ? 2 : 1 }
}

enum WindUnit: String, CaseIterable, Identifiable {
    case mph, kmh = "km/h", ms = "m/s"
    var id: String { rawValue }

    func convert(_ mph: Double) -> Double {
        switch self {
        case .mph: return mph
        case .kmh: return mph * 1.60934
        case .ms: return mph * 0.44704
        }
    }
}

enum RainUnit: String, CaseIterable, Identifiable {
    case inches = "in", mm
    var id: String { rawValue }

    func convert(_ inches: Double) -> Double {
        self == .inches ? inches : inches * 25.4
    }

    var digits: Int { self == .inches ? 2 : 1 }
}

enum UnitKey {
    static let temp = "unitTemp"
    static let pressure = "unitPressure"
    static let wind = "unitWind"
    static let rain = "unitRain"
}

extension Units {
    /// The units chosen in Settings, read without a SwiftUI view (used by widgets, intents and notifications).
    static func saved() -> Units {
        let d = UserDefaults.standard
        return Units(
            temp: d.string(forKey: UnitKey.temp) ?? TempUnit.fahrenheit.rawValue,
            pressure: d.string(forKey: UnitKey.pressure) ?? PressureUnit.inHg.rawValue,
            wind: d.string(forKey: UnitKey.wind) ?? WindUnit.mph.rawValue,
            rain: d.string(forKey: UnitKey.rain) ?? RainUnit.inches.rawValue
        )
    }
}
