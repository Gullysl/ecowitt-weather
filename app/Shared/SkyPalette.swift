import SwiftUI

enum SkyPalette {
    /// Background gradients chosen to match the weather and the sun position.
    /// Sun visuals are deliberately not drawn; a clear day is just a clear blue sky.
    static func colors(phase: DayPhase, condition: String) -> [Color] {
        switch phase {
        case .night:
            switch condition {
            case "clear-night":
                // Clear night: deep navy, stars are drawn over this.
                return [Color(red: 0.015, green: 0.03, blue: 0.11), Color(red: 0.07, green: 0.13, blue: 0.28)]
            case "partlycloudy":
                // Some stars, darker than clear night.
                return [Color(red: 0.025, green: 0.04, blue: 0.10), Color(red: 0.08, green: 0.12, blue: 0.23)]
            case "cloudy":
                // Cloudy night: dark charcoal-navy, no stars, not grey daylight.
                return [Color(red: 0.028, green: 0.04, blue: 0.065), Color(red: 0.065, green: 0.085, blue: 0.135)]
            case "rainy":
                return [Color(red: 0.022, green: 0.032, blue: 0.055), Color(red: 0.055, green: 0.08, blue: 0.125)]
            case "pouring", "lightning-rainy":
                return [Color(red: 0.015, green: 0.024, blue: 0.048), Color(red: 0.045, green: 0.065, blue: 0.11)]
            case "snowy", "snowy-rainy":
                // Snow reflects a little light, so a snowy night is a cool slate rather than black.
                return [Color(red: 0.07, green: 0.09, blue: 0.14), Color(red: 0.15, green: 0.19, blue: 0.28)]
            case "fog":
                return [Color(red: 0.055, green: 0.06, blue: 0.075), Color(red: 0.11, green: 0.12, blue: 0.15)]
            case "exceptional":
                return [Color(red: 0.06, green: 0.045, blue: 0.06), Color(red: 0.13, green: 0.10, blue: 0.13)]
            default:
                return [Color(red: 0.015, green: 0.03, blue: 0.11), Color(red: 0.07, green: 0.13, blue: 0.28)]
            }
        case .dawn:
            switch condition {
            case "cloudy", "exceptional":
                return [Color(red: 0.28, green: 0.27, blue: 0.40), Color(red: 0.54, green: 0.48, blue: 0.58)]
            case "rainy", "pouring", "lightning-rainy":
                return [Color(red: 0.20, green: 0.22, blue: 0.33), Color(red: 0.40, green: 0.39, blue: 0.48)]
            case "snowy", "snowy-rainy":
                return [Color(red: 0.42, green: 0.44, blue: 0.62), Color(red: 0.78, green: 0.72, blue: 0.80)]
            case "fog":
                return [Color(red: 0.38, green: 0.36, blue: 0.44), Color(red: 0.64, green: 0.58, blue: 0.62)]
            default:
                // Clear dawn: soft violet into warm peach.
                return [Color(red: 0.30, green: 0.28, blue: 0.56), Color(red: 0.96, green: 0.64, blue: 0.54)]
            }
        case .dusk:
            switch condition {
            case "cloudy", "exceptional":
                return [Color(red: 0.20, green: 0.21, blue: 0.34), Color(red: 0.42, green: 0.35, blue: 0.43)]
            case "rainy", "pouring", "lightning-rainy":
                return [Color(red: 0.15, green: 0.18, blue: 0.28), Color(red: 0.31, green: 0.30, blue: 0.38)]
            case "snowy", "snowy-rainy":
                return [Color(red: 0.30, green: 0.34, blue: 0.52), Color(red: 0.64, green: 0.58, blue: 0.68)]
            case "fog":
                return [Color(red: 0.28, green: 0.28, blue: 0.36), Color(red: 0.50, green: 0.46, blue: 0.50)]
            default:
                // Clear dusk: blue-violet into warm coral.
                return [Color(red: 0.18, green: 0.22, blue: 0.48), Color(red: 0.94, green: 0.50, blue: 0.36)]
            }
        case .day:
            switch condition {
            case "sunny", "clear-night":
                return [Color(red: 0.13, green: 0.42, blue: 0.82), Color(red: 0.42, green: 0.69, blue: 0.94)]
            case "partlycloudy":
                return [Color(red: 0.24, green: 0.49, blue: 0.78), Color(red: 0.58, green: 0.75, blue: 0.91)]
            case "cloudy":
                return [Color(red: 0.30, green: 0.36, blue: 0.44), Color(red: 0.52, green: 0.57, blue: 0.64)]
            case "rainy":
                return [Color(red: 0.21, green: 0.27, blue: 0.35), Color(red: 0.39, green: 0.46, blue: 0.55)]
            case "pouring", "lightning-rainy":
                return [Color(red: 0.13, green: 0.18, blue: 0.26), Color(red: 0.28, green: 0.34, blue: 0.43)]
            case "snowy":
                // Bright icy blue-grey, lighter than rain cloud.
                return [Color(red: 0.55, green: 0.63, blue: 0.73), Color(red: 0.78, green: 0.84, blue: 0.91)]
            case "snowy-rainy":
                return [Color(red: 0.42, green: 0.49, blue: 0.58), Color(red: 0.63, green: 0.69, blue: 0.77)]
            case "fog":
                return [Color(red: 0.50, green: 0.53, blue: 0.57), Color(red: 0.71, green: 0.73, blue: 0.76)]
            case "exceptional":
                return [Color(red: 0.20, green: 0.18, blue: 0.22), Color(red: 0.38, green: 0.34, blue: 0.38)]
            default:
                return [Color(red: 0.13, green: 0.42, blue: 0.82), Color(red: 0.42, green: 0.69, blue: 0.94)]
            }
        }
    }
}
