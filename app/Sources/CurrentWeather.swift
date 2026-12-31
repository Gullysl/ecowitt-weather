import Foundation

/// The weather at the station right now, from the latest readings rather than the next hour's forecast.
enum CurrentWeather {
    /// A condition key understood by `Condition.symbol` / `Condition.label` and the sky backgrounds.
    static func condition(current: Current?, forecast: Forecast?, at date: Date = Date()) -> String {
        if let rate = current?.rain_rate, rate > 0 {
            // Rain, sleet or snow, from the wet-bulb temperature (same thresholds as the model).
            if let tF = current?.temp_out_f, let humidity = current?.hum_out {
                let wb = wetBulb(celsius: (tF - 32) * 5 / 9, humidity: humidity)
                if wb <= -2 { return "snowy" }
                if wb <= 1 { return "snowy-rainy" }
            }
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
            case "cloudy", "exceptional", "rainy", "pouring", "lightning-rainy", "snowy", "snowy-rainy":
                return "cloudy"
            case "partlycloudy": return "partlycloudy"
            case "fog": return "fog"
            default: return "clear-night"
            }
        }
        switch next {
        case "cloudy", "exceptional", "rainy", "pouring", "lightning-rainy", "snowy", "snowy-rainy":
            return "cloudy"
        case "partlycloudy": return "partlycloudy"
        case "fog": return "fog"
        case "sunny": return "sunny"
        default: return "cloudy"
        }
    }

    /// Stull's wet-bulb approximation: temperature and humidity to wet-bulb (°C).
    static func wetBulb(celsius: Double, humidity: Double) -> Double {
        let rh = min(100, max(1, humidity))
        return celsius * atan(0.151977 * sqrt(rh + 8.313659))
            + atan(celsius + rh)
            - atan(rh - 1.676331)
            + 0.00391838 * pow(rh, 1.5) * atan(0.023101 * rh)
            - 4.686035
    }
}
