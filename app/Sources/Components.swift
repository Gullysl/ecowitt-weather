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
        case "sunny": return "Sunny"
        case "clear-night": return "Clear"
        case "partlycloudy": return "Partly cloudy"
        case "cloudy": return "Cloudy"
        case "fog": return "Fog"
        case "rainy": return "Rain"
        case "pouring": return "Heavy rain"
        case "snowy": return "Snow"
        case "snowy-rainy": return "Sleet"
        case "lightning-rainy": return "Thunderstorm"
        case "windy", "windy-variant": return "Windy"
        case "exceptional": return "Severe"
        default: return condition.capitalized
        }
    }
}

struct Units {
    let temp: TempUnit
    let pressure: PressureUnit
    let wind: WindUnit
    let rain: RainUnit

    init(temp: String, pressure: String, wind: String, rain: String) {
        self.temp = TempUnit(rawValue: temp) ?? .fahrenheit
        self.pressure = PressureUnit(rawValue: pressure) ?? .inHg
        self.wind = WindUnit(rawValue: wind) ?? .mph
        self.rain = RainUnit(rawValue: rain) ?? .inches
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

    func pressureInHg(_ inHg: Double?) -> String {
        guard let inHg else { return "—" }
        return String(format: "%.\(pressure.digits)f", pressure.convert(inHg)) + " " + pressure.rawValue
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
