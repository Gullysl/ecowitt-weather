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
                (0, "Freezing", "Frost is likely on clear nights. Cover plants.", "Below 0°C (32°F)"),
                (8, "Cold", "Wear warm layers outdoors.", "0–8°C (32–46°F)"),
                (15, "Cool", "Light jacket weather.", "8–15°C (46–59°F)"),
                (22, "Mild", "Comfortable for most people.", "15–22°C (59–72°F)"),
                (28, "Warm", "Comfortable in light clothes.", "22–28°C (72–82°F)"),
                (.infinity, "Hot", "Drink plenty of water and take breaks in the shade.", "Above 28°C (82°F)"),
            ]
            return build(
                what: "The air temperature outside, measured at your station.",
                value: c?.temp_out_f.map { ($0 - 32) * 5 / 9 }, bands: bands
            )

        case .wind:
            let bands: [Band] = [
                (1, "Calm", "Smoke rises straight up. Barely a breeze.", "Under 1 mph (1.6 km/h)"),
                (8, "Light breeze", "Leaves rustle. Pleasant for most activities.", "1–7 mph (2–11 km/h)"),
                (19, "Moderate breeze", "Small branches move. Noticeable outdoors.", "8–18 mph (13–29 km/h)"),
                (39, "Strong wind", "Large branches move. Hard to walk into it.", "19–38 mph (31–61 km/h)"),
                (.infinity, "Gale", "Dangerous outdoors. Secure loose items.", "39 mph (63 km/h) and over"),
            ]
            return build(
                what: "How fast the wind is blowing, averaged over the last few minutes. Gusts are short bursts that are stronger.",
                value: c?.wind_mph, bands: bands
            )

        case .pressure:
            let bands: [Band] = [
                (29.5, "Low", "Low pressure often brings cloud and rain.", "Below 29.5 inHg (1000 hPa)"),
                (30.2, "Normal", "Typical for this time. Weather is not changing much.", "29.5–30.2 inHg (1000–1023 hPa)"),
                (.infinity, "High", "High pressure usually means settled, drier weather.", "Above 30.2 inHg (1023 hPa)"),
            ]
            var insight = build(
                what: "Air pressure, adjusted to sea level so it can be compared with forecasts. Falling pressure usually means the weather is changing.",
                value: c?.pressure_inhg, bands: bands
            )
            if let trend = pressureTrend(history) {
                insight = Insight(what: insight.what, status: insight.status, detail: insight.detail + " " + trend, guide: insight.guide)
            }
            return insight

        case .humidity:
            let bands: [Band] = [
                (30, "Dry", "The air feels dry. Drink water and use moisturiser if needed.", "Below 30%"),
                (60, "Comfortable", "Most people feel comfortable at this level.", "30–60%"),
                (75, "Humid", "Feels muggy, especially in warm weather.", "60–75%"),
                (.infinity, "Very humid", "Feels damp and sticky. Mould is more likely indoors.", "Above 75%"),
            ]
            return build(
                what: "How much water is in the air, as a percentage of the most it could hold at this temperature.",
                value: c?.hum_out, bands: bands
            )

        case .rain:
            let bands: [Band] = [
                (0.01, "Not raining", "No rain is falling right now.", "None"),
                (0.1, "Light rain", "A waterproof coat is enough.", "Under 0.1 in/h (2.5 mm/h)"),
                (0.2, "Moderate rain", "Steady rain. Expect wet roads.", "0.1–0.2 in/h (2.5–5 mm/h)"),
                (.infinity, "Heavy rain", "Stay dry and take care on the roads.", "Over 0.2 in/h (5 mm/h)"),
            ]
            var insight = build(
                what: "How fast rain is falling right now, and how much has fallen today.",
                value: c?.rain_rate, bands: bands
            )
            if let total = c?.rain_daily, total > 0 {
                insight = Insight(what: insight.what, status: insight.status, detail: insight.detail + " Rain today so far: \(units.rainInches(total)).", guide: insight.guide)
            }
            return insight

        case .uv:
            let bands: [Band] = [
                (3, "Low", "No protection needed for most people.", "0–2"),
                (6, "Moderate", "Wear sunscreen if you're outside for a long time.", "3–5"),
                (8, "High", "Use sunscreen, a hat and shade in the middle of the day.", "6–7"),
                (11, "Very high", "Limit time in the sun between 11am and 3pm.", "8–10"),
                (.infinity, "Extreme", "Avoid the sun in the middle of the day.", "11 and above"),
            ]
            return build(
                what: "UV index measures how strong the sun's skin-damaging rays are. Solar radiation is the total sunlight energy reaching the ground.",
                value: c?.uvi, bands: bands
            )

        case .indoor:
            let bands: [Band] = [
                (18, "Cool", "Cooler than most people like indoors.", "Below 18°C (64°F)"),
                (24, "Comfortable", "A good indoor temperature.", "18–24°C (64–75°F)"),
                (.infinity, "Warm", "Warmer than most people like indoors.", "Above 24°C (75°F)"),
            ]
            let humidityGuide = [
                GuideRow(range: "Humidity below 30%", meaning: "Dry air. Can irritate skin, eyes and throat. A humidifier helps."),
                GuideRow(range: "Humidity 30–60%", meaning: "Comfortable for most people and homes."),
                GuideRow(range: "Humidity 60–70%", meaning: "A little damp. Ventilate when cooking or showering."),
                GuideRow(range: "Humidity above 70%", meaning: "Damp. Mould can grow on walls and windows. Ventilate and dry clothes outside if you can."),
            ]
            var insight = build(
                what: "The temperature and humidity inside your home, measured by the station's indoor sensor.",
                value: c?.temp_in_f.map { ($0 - 32) * 5 / 9 }, bands: bands
            )
            if let rh = c?.hum_in {
                let words: String
                switch rh {
                case ..<30: words = "Dry air. A humidifier may help."
                case ..<60: words = "Comfortable humidity."
                case ..<70: words = "A little damp. Ventilate when cooking or showering."
                default: words = "Damp. Ventilate to stop mould."
                }
                insight = Insight(
                    what: insight.what,
                    status: insight.status,
                    detail: insight.detail + " Humidity is \(Int(rh.rounded()))%. " + words,
                    guide: insight.guide + humidityGuide
                )
            }
            return insight
        }
    }

    private static func build(what: String, value: Double?, bands: [Band]) -> Insight {
        let guide = bands.map { GuideRow(range: $0.range, meaning: $0.detail) }
        guard let value else {
            return Insight(what: what, status: "No reading", detail: "The station hasn't sent a reading for this yet.", guide: guide)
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
            return "Pressure has been falling over the last 3 hours, so the weather may be changing."
        }
        if change >= 0.05 {
            return "Pressure has been rising over the last 3 hours, so conditions are likely to improve."
        }
        return "Pressure has been steady over the last 3 hours."
    }
}
