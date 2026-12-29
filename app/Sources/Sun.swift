import Foundation

enum Sun {
    /// The station's location, supplied by the server (keys.env on the Pi). Until the app has
    /// fetched it, a neutral placeholder is used.
    static var latitude: Double { UserDefaults.standard.object(forKey: "stationLatitude") as? Double ?? 51.5 }
    static var longitude: Double { UserDefaults.standard.object(forKey: "stationLongitude") as? Double ?? -0.1 }

    /// Solar elevation above the horizon in degrees, and whether the sun is in the morning half of its day.
    static func position(at date: Date) -> (elevation: Double, morning: Bool) {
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

extension Sun {
    /// Sunrise and sunset on the local calendar day, found by stepping through the day a minute at a time.
    static func riseAndSet(on day: Date) -> (rise: Date?, set: Date?) {
        let start = Calendar.current.startOfDay(for: day)
        let horizon = -0.833
        var rise: Date?
        var set: Date?
        var previous = position(at: start).elevation
        for minute in 1...1440 {
            let time = start.addingTimeInterval(Double(minute) * 60)
            let elevation = position(at: time).elevation
            if previous < horizon && elevation >= horizon && rise == nil { rise = time }
            if previous >= horizon && elevation < horizon && rise != nil && set == nil { set = time }
            previous = elevation
        }
        return (rise, set)
    }
}

enum DayPhase {
    case night, dawn, day, dusk

    static func at(_ date: Date) -> DayPhase {
        let sun = Sun.position(at: date)
        if sun.elevation < -6 { return .night }
        if sun.elevation < 8 { return sun.morning ? .dawn : .dusk }
        return .day
    }
}

enum SkyReading {
    /// Compares measured sunlight with a clear sky at the same sun angle (Haurwitz model).
    /// Returns a weather condition name, or nil when the sun is too low to judge.
    static func condition(solarWm2: Double, at date: Date) -> String? {
        let elevation = Sun.position(at: date).elevation
        guard elevation > 10 else { return nil }
        let s = sin(elevation * Double.pi / 180)
        let clearSky = 1098 * s * exp(-0.057 / s)
        guard clearSky > 0 else { return nil }
        let ratio = solarWm2 / clearSky
        if ratio >= 0.7 { return "sunny" }
        if ratio >= 0.35 { return "partlycloudy" }
        return "cloudy"
    }
}
