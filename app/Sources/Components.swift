import SwiftUI

struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

enum Condition {
    static func symbol(_ condition: String) -> String {
        switch condition {
        case "sunny": return "sun.max.fill"
        case "clear-night": return "moon.stars.fill"
        case "partlycloudy": return "cloud.sun.fill"
        case "cloudy": return "cloud.fill"
        case "fog": return "cloud.fog.fill"
        case "rainy": return "cloud.rain.fill"
        case "pouring": return "cloud.heavyrain.fill"
        case "snowy": return "cloud.snow.fill"
        case "snowy-rainy": return "cloud.sleet.fill"
        case "lightning-rainy": return "cloud.bolt.rain.fill"
        case "windy", "windy-variant": return "wind"
        case "exceptional": return "exclamationmark.triangle.fill"
        default: return "cloud"
        }
    }

    static func label(_ condition: String) -> String {
        switch condition {
        case "sunny": return L10n.tr("Sunny")
        case "clear-night": return L10n.tr("Clear")
        case "partlycloudy": return L10n.tr("Partly cloudy")
        case "cloudy": return L10n.tr("Cloudy")
        case "fog": return L10n.tr("Fog")
        case "rainy": return L10n.tr("Rain")
        case "pouring": return L10n.tr("Heavy rain")
        case "snowy": return L10n.tr("Snow")
        case "snowy-rainy": return L10n.tr("Sleet")
        case "lightning-rainy": return L10n.tr("Thunderstorm")
        case "windy", "windy-variant": return L10n.tr("Windy")
        case "exceptional": return L10n.tr("Severe")
        default: return condition.capitalized
        }
    }
}

struct Units {
    let temp: TempUnit
    let pressure: PressureUnit
    let wind: WindUnit
    let rain: RainUnit
    let pressureReference: PressureReference
    let qnhFactor: Double

    init(temp: String, pressure: String, wind: String, rain: String,
         pressureReference: PressureReference = PressureReference.saved,
         qnhFactor: Double = PressureSettings.qnhFactor) {
        self.temp = TempUnit(rawValue: temp) ?? .fahrenheit
        self.pressure = PressureUnit(rawValue: pressure) ?? .inHg
        self.wind = WindUnit(rawValue: wind) ?? .mph
        self.rain = RainUnit(rawValue: rain) ?? .inches
        self.pressureReference = pressureReference
        self.qnhFactor = qnhFactor
    }

    /// The fraction sea-level pressure is multiplied by to give station pressure (1 when sea level is shown).
    var pressureScaleFromSeaLevel: Double {
        pressureReference == .station ? 1 / qnhFactor : 1
    }

    func pressureFromSeaLevel(_ seaLevelInHg: Double) -> Double {
        seaLevelInHg * pressureScaleFromSeaLevel
    }

    /// A sea-level pressure (inHg) converted to the chosen reference and pressure unit.
    func pressureValueFromSeaLevel(_ seaLevelInHg: Double) -> Double {
        pressure.convert(pressureFromSeaLevel(seaLevelInHg))
    }

    /// A sea-level pressure in hPa converted to the chosen reference and pressure unit.
    func pressureValueFromSeaLevelHPa(_ seaLevelHPa: Double) -> Double {
        pressureValueFromSeaLevel(seaLevelHPa / 33.8639)
    }

    func tempC(_ celsius: Double?) -> String {
        guard let celsius else { return "—" }
        let v = temp == .fahrenheit ? celsius * 9 / 5 + 32 : celsius
        return String(format: "%.0f", v) + temp.rawValue
    }

    func windMph(_ mph: Double?, digits: Int = 0) -> String {
        guard let mph else { return "—" }
        return String(format: "%.\(digits)f", wind.convert(mph)) + " " + wind.rawValue
    }

    /// Formats a sea-level pressure (inHg) in the chosen reference and unit.
    func pressureInHg(_ inHg: Double?) -> String {
        guard let inHg else { return "—" }
        return String(format: "%.\(pressure.digits)f", pressureValueFromSeaLevel(inHg)) + " " + pressure.rawValue
    }

    func rainInches(_ inches: Double?, perHour: Bool = false) -> String {
        guard let inches else { return "—" }
        return String(format: "%.\(rain.digits)f", rain.convert(inches)) + " " + rain.rawValue + (perHour ? "/h" : "")
    }

    func tempF(_ fahrenheit: Double?) -> String {
        tempC(fahrenheit.map { ($0 - 32) * 5 / 9 })
    }

    func tempDisplay(celsius: Double) -> Double {
        temp == .fahrenheit ? celsius * 9 / 5 + 32 : celsius
    }
}
