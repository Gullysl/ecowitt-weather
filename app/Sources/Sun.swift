import Foundation

extension Sun {
    /// The station's location, supplied by the server (keys.env on the Pi). Until the app has
    /// fetched it, a neutral placeholder is used.
    static var latitude: Double { UserDefaults.standard.object(forKey: "stationLatitude") as? Double ?? 51.5 }
    static var longitude: Double { UserDefaults.standard.object(forKey: "stationLongitude") as? Double ?? -0.1 }

    static func position(at date: Date) -> (elevation: Double, morning: Bool) {
        position(at: date, latitude: latitude, longitude: longitude)
    }
}

extension DayPhase {
    static func at(_ date: Date) -> DayPhase {
        at(date, latitude: Sun.latitude, longitude: Sun.longitude)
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
