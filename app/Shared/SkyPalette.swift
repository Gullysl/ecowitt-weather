import SwiftUI

enum SkyPalette {
    static let overcastConditions = ["rainy", "pouring", "lightning-rainy", "snowy-rainy", "fog", "cloudy", "exceptional"]

    static func colors(phase: DayPhase, condition: String) -> [Color] {
        let overcast = overcastConditions.contains(condition)
        let grey = [Color(red: 0.28, green: 0.34, blue: 0.42), Color(red: 0.46, green: 0.54, blue: 0.64)]
        switch phase {
        case .night:
            return overcast
                ? [Color(red: 0.14, green: 0.17, blue: 0.22), Color(red: 0.24, green: 0.28, blue: 0.34)]
                : [Color(red: 0.04, green: 0.08, blue: 0.20), Color(red: 0.12, green: 0.22, blue: 0.42)]
        case .dawn:
            return [Color(red: 0.36, green: 0.32, blue: 0.58), Color(red: 0.98, green: 0.66, blue: 0.55)]
        case .dusk:
            return [Color(red: 0.20, green: 0.24, blue: 0.50), Color(red: 0.96, green: 0.52, blue: 0.38)]
        case .day:
            return overcast ? grey : [Color(red: 0.16, green: 0.46, blue: 0.84), Color(red: 0.46, green: 0.72, blue: 0.95)]
        }
    }
}
