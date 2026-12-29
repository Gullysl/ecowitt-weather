import Foundation

struct GuideRow: Identifiable {
    let range: String
    let meaning: String

    var id: String { range }
}

struct Insight {
    let what: String
    let status: String
    let detail: String
    let guide: [GuideRow]
}

enum Insights {
    private typealias Band = (upper: Double, status: String, detail: String, range: String)

    static func make(_ kind: DetailKind, current c: Current?, history: History?, units: Units) -> Insight {
        switch kind {
        case .temperature:
            let bands: [Band] = [
                (0, L10n.tr("Freezing"), L10n.tr("Frost is likely on clear nights. Cover plants."), L10n.tr("Below 0°C (32°F)")),
                (8, L10n.tr("Cold"), L10n.tr("Wear warm layers outdoors."), L10n.tr("0–8°C (32–46°F)")),
                (15, L10n.tr("Cool"), L10n.tr("Light jacket weather."), L10n.tr("8–15°C (46–59°F)")),
                (22, L10n.tr("Mild"), L10n.tr("Comfortable for most people."), L10n.tr("15–22°C (59–72°F)")),
                (28, L10n.tr("Warm"), L10n.tr("Comfortable in light clothes."), L10n.tr("22–28°C (72–82°F)")),
                (.infinity, L10n.tr("Hot"), L10n.tr("Drink plenty of water and take breaks in the shade."), L10n.tr("Above 28°C (82°F)")),
            ]
            return build(
                what: L10n.tr("The air temperature outside, measured at your station."),
                value: c?.temp_out_f.map { ($0 - 32) * 5 / 9 }, bands: bands
            )

        case .wind:
            let bands: [Band] = [
                (1, L10n.tr("Calm"), L10n.tr("Smoke rises straight up. Barely a breeze."), L10n.tr("Under 1 mph (1.6 km/h)")),
                (8, L10n.tr("Light breeze"), L10n.tr("Leaves rustle. Pleasant for most activities."), L10n.tr("1–7 mph (2–11 km/h)")),
                (19, L10n.tr("Moderate breeze"), L10n.tr("Small branches move. Noticeable outdoors."), L10n.tr("8–18 mph (13–29 km/h)")),
                (39, L10n.tr("Strong wind"), L10n.tr("Large branches move. Hard to walk into it."), L10n.tr("19–38 mph (31–61 km/h)")),
                (.infinity, L10n.tr("Gale"), L10n.tr("Dangerous outdoors. Secure loose items."), L10n.tr("39 mph (63 km/h) and over")),
            ]
            return build(
                what: L10n.tr("How fast the wind is blowing, averaged over the last few minutes. Gusts are short bursts that are stronger."),
                value: c?.wind_mph, bands: bands
            )

        case .pressure:
            // The usual 29.5 / 30.2 inHg thresholds are sea-level values; scale them for station pressure.
            let f = units.pressureScaleFromSeaLevel
            let low = 29.5 * f
            let high = 30.2 * f
            let bands: [Band] = [
                (low, L10n.tr("Low"), L10n.tr("Low pressure often brings cloud and rain."),
                 String(format: L10n.tr("Below %.1f inHg (%.0f hPa)"), low, 1000 * f)),
                (high, L10n.tr("Normal"), L10n.tr("Typical for this time. Weather is not changing much."),
                 String(format: L10n.tr("%.1f–%.1f inHg (%.0f–%.0f hPa)"), low, high, 1000 * f, 1023 * f)),
                (.infinity, L10n.tr("High"), L10n.tr("High pressure usually means settled, drier weather."),
                 String(format: L10n.tr("Above %.1f inHg (%.0f hPa)"), high, 1023 * f)),
            ]
            var insight = build(
                what: units.pressureReference == .station
                    ? L10n.tr("Air pressure as measured at the station, without adjusting to sea level. Falling pressure usually means the weather is changing.")
                    : L10n.tr("Air pressure, adjusted to sea level so it can be compared with forecasts. Falling pressure usually means the weather is changing."),
                value: c?.pressure_inhg.map { units.pressureFromSeaLevel($0) }, bands: bands
            )
            if let trend = pressureTrend(history) {
                insight = Insight(what: insight.what, status: insight.status, detail: insight.detail + " " + trend, guide: insight.guide)
            }
            return insight

        case .humidity:
            let bands: [Band] = [
                (30, L10n.tr("Dry"), L10n.tr("The air feels dry. Drink water and use moisturiser if needed."), L10n.tr("Below 30%")),
                (60, L10n.tr("Comfortable"), L10n.tr("Most people feel comfortable at this level."), L10n.tr("30–60%")),
                (75, L10n.tr("Humid"), L10n.tr("Feels muggy, especially in warm weather."), L10n.tr("60–75%")),
                (.infinity, L10n.tr("Very humid"), L10n.tr("Feels damp and sticky. Mould is more likely indoors."), L10n.tr("Above 75%")),
            ]
            return build(
                what: L10n.tr("How much water is in the air, as a percentage of the most it could hold at this temperature."),
                value: c?.hum_out, bands: bands
            )

        case .rain:
            let bands: [Band] = [
                (0.01, L10n.tr("Not raining"), L10n.tr("No rain is falling right now."), L10n.tr("None")),
                (0.1, L10n.tr("Light rain"), L10n.tr("A waterproof coat is enough."), L10n.tr("Under 0.1 in/h (2.5 mm/h)")),
                (0.2, L10n.tr("Moderate rain"), L10n.tr("Steady rain. Expect wet roads."), L10n.tr("0.1–0.2 in/h (2.5–5 mm/h)")),
                (.infinity, L10n.tr("Heavy rain"), L10n.tr("Stay dry and take care on the roads."), L10n.tr("Over 0.2 in/h (5 mm/h)")),
            ]
            var insight = build(
                what: L10n.tr("How fast rain is falling right now, and how much has fallen today."),
                value: c?.rain_rate, bands: bands
            )
            if let total = c?.rain_daily, total > 0 {
                insight = Insight(what: insight.what, status: insight.status, detail: insight.detail + " " + L10n.tr("Rain today so far: %@.", units.rainInches(total)), guide: insight.guide)
            }
            return insight

        case .uv:
            let bands: [Band] = [
                (3, L10n.tr("Low"), L10n.tr("No protection needed for most people."), L10n.tr("0–2")),
                (6, L10n.tr("Moderate"), L10n.tr("Wear sunscreen if you're outside for a long time."), L10n.tr("3–5")),
                (8, L10n.tr("High"), L10n.tr("Use sunscreen, a hat and shade in the middle of the day."), L10n.tr("6–7")),
                (11, L10n.tr("Very high"), L10n.tr("Limit time in the sun between 11am and 3pm."), L10n.tr("8–10")),
                (.infinity, L10n.tr("Extreme"), L10n.tr("Avoid the sun in the middle of the day."), L10n.tr("11 and above")),
            ]
            return build(
                what: L10n.tr("UV index measures how strong the sun's skin-damaging rays are. Solar radiation is the total sunlight energy reaching the ground."),
                value: c?.uvi, bands: bands
            )

        case .indoor:
            let bands: [Band] = [
                (18, L10n.tr("Cool"), L10n.tr("Cooler than most people like indoors."), L10n.tr("Below 18°C (64°F)")),
                (24, L10n.tr("Comfortable"), L10n.tr("A good indoor temperature."), L10n.tr("18–24°C (64–75°F)")),
                (.infinity, L10n.tr("Warm"), L10n.tr("Warmer than most people like indoors."), L10n.tr("Above 24°C (75°F)")),
            ]
            let humidityGuide = [
                GuideRow(range: L10n.tr("Humidity below 30%"), meaning: L10n.tr("Dry air. Can irritate skin, eyes and throat. A humidifier helps.")),
                GuideRow(range: L10n.tr("Humidity 30–60%"), meaning: L10n.tr("Comfortable for most people and homes.")),
                GuideRow(range: L10n.tr("Humidity 60–70%"), meaning: L10n.tr("A little damp. Ventilate when cooking or showering.")),
                GuideRow(range: L10n.tr("Humidity above 70%"), meaning: L10n.tr("Damp. Mould can grow on walls and windows. Ventilate and dry clothes outside if you can.")),
            ]
            var insight = build(
                what: L10n.tr("The temperature and humidity inside your home, measured by the station's indoor sensor."),
                value: c?.temp_in_f.map { ($0 - 32) * 5 / 9 }, bands: bands
            )
            if let rh = c?.hum_in {
                let words: String
                switch rh {
                case ..<30: words = L10n.tr("Dry air. A humidifier may help.")
                case ..<60: words = L10n.tr("Comfortable humidity.")
                case ..<70: words = L10n.tr("A little damp. Ventilate when cooking or showering.")
                default: words = L10n.tr("Damp. Ventilate to stop mould.")
                }
                insight = Insight(
                    what: insight.what,
                    status: insight.status,
                    detail: insight.detail + " " + L10n.tr("Humidity is %lld%%.", Int(rh.rounded())) + " " + words,
                    guide: insight.guide + humidityGuide
                )
            }
            return insight
        }
    }

    private static func build(what: String, value: Double?, bands: [Band]) -> Insight {
        let guide = bands.map { GuideRow(range: $0.range, meaning: $0.detail) }
        guard let value else {
            return Insight(what: what, status: L10n.tr("No reading"), detail: L10n.tr("The station hasn't sent a reading for this yet."), guide: guide)
        }
        let band = bands.first { value < $0.upper } ?? bands[bands.count - 1]
        return Insight(what: what, status: band.status, detail: band.detail, guide: guide)
    }

    private static func pressureTrend(_ history: History?) -> String? {
        let points = (history?.points ?? []).compactMap { p -> (Int, Double)? in
            guard let v = p.metrics["pressure_inhg"]?.avg else { return nil }
            return (p.t, v)
        }
        guard let latest = points.last else { return nil }
        let earlier = points.filter { $0.0 <= latest.0 - 10800 }.last
        guard let earlier else { return nil }
        let change = latest.1 - earlier.1
        if change <= -0.05 {
            return L10n.tr("Pressure has been falling over the last 3 hours, so the weather may be changing.")
        }
        if change >= 0.05 {
            return L10n.tr("Pressure has been rising over the last 3 hours, so conditions are likely to improve.")
        }
        return L10n.tr("Pressure has been steady over the last 3 hours.")
    }
}
