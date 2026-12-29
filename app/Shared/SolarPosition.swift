import Foundation

enum Sun {
    /// Solar elevation above the horizon in degrees, and whether the sun is in the morning half of its day.
    static func position(at date: Date, latitude: Double, longitude: Double) -> (elevation: Double, morning: Bool) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        let dayOfYear = Double(calendar.ordinality(of: .day, in: .year, for: date) ?? 1)
        let hourUTC = Double(calendar.component(.hour, from: date)) + Double(calendar.component(.minute, from: date)) / 60

        let g = 2 * Double.pi / 365 * (dayOfYear - 1 + (hourUTC - 12) / 24)
        let declination = 0.006918 - 0.399912 * cos(g) + 0.070257 * sin(g) - 0.006758 * cos(2 * g)
            + 0.000907 * sin(2 * g) - 0.002697 * cos(3 * g) + 0.00148 * sin(3 * g)
        let equationOfTime = 229.18 * (0.000075 + 0.001868 * cos(g) - 0.032077 * sin(g)
            - 0.014615 * cos(2 * g) - 0.040849 * sin(2 * g))

        let trueSolarMinutes = hourUTC * 60 + equationOfTime + 4 * longitude
        let hourAngle = (trueSolarMinutes / 4 - 180) * Double.pi / 180
        let lat = latitude * Double.pi / 180
        let cosZenith = sin(lat) * sin(declination) + cos(lat) * cos(declination) * cos(hourAngle)
        let elevation = (Double.pi / 2 - acos(min(1, max(-1, cosZenith)))) * 180 / Double.pi
        return (elevation, hourAngle < 0)
    }
}

enum DayPhase {
    case night, dawn, day, dusk

    static func at(_ date: Date, latitude: Double, longitude: Double) -> DayPhase {
        let sun = Sun.position(at: date, latitude: latitude, longitude: longitude)
        if sun.elevation < -6 { return .night }
        if sun.elevation < 8 { return sun.morning ? .dawn : .dusk }
        return .day
    }
}
