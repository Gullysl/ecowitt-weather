import Foundation

/// The weather at the station right now, from the latest readings rather than the next hour's forecast.
enum CurrentWeather {
    /// A condition key understood by `Condition.symbol` / `Condition.label` and the sky backgrounds.
    static func condition(current: Current?, forecast: Forecast?, at date: Date = Date()) -> String {
        if let rate = current?.rain_rate, rate > 0 {
            return rate >= 0.2 ? "pouring" : "rainy"
        }
        // Sunlight is the station's own view of the sky during the day.
        if let solar = current?.solar_wm2, let sky = SkyReading.condition(solarWm2: solar, at: date) {
            return sky
        }
        // No sun (night, dawn/dusk or no solar sensor): only take cloud and fog from the forecast.
        // Rain and snow from the next hour must not make it look like it is raining now.
        let next = forecast?.hours.first?.condition
        if DayPhase.at(date) == .night {
            switch next {
            case "cloudy", "exceptional": return "cloudy"
            case "partlycloudy": return "partlycloudy"
            case "fog": return "fog"
            default: return "clear-night"
            }
        }
        switch next {
        case "cloudy", "exceptional": return "cloudy"
        case "partlycloudy": return "partlycloudy"
        case "fog": return "fog"
        case "sunny": return "sunny"
        default: return "cloudy"
        }
    }
}
