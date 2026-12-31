import Foundation

struct Pattern: Identifiable {
    let icon: String
    let title: String
    let explanation: String

    var id: String { title }
}

enum Explainer {
    /// The run of hours with a chance of rain of at least 40%, from its first hour to its last, with the peak hour.
    static func rainWindow(_ hours: [ForecastHour]) -> (start: ForecastHour, end: ForecastHour, peak: ForecastHour)? {
        guard let startIndex = hours.firstIndex(where: { $0.precip_prob >= 40 }) else { return nil }
        var endIndex = startIndex
        while endIndex + 1 < hours.count, hours[endIndex + 1].precip_prob >= 40 { endIndex += 1 }
        let run = hours[startIndex...endIndex]
        let peak = run.max { $0.precip_prob < $1.precip_prob } ?? hours[startIndex]
        return (hours[startIndex], hours[endIndex], peak)
    }

    static func summary(_ c: Current, units: Units) -> String {
        let month = Calendar.current.component(.month, from: Date())
        let season: String
        let baseline: Double
        // Natural English season phrases ("a cold winter’s day"), each with a French equivalent.
        let withFeelKey: String
        let withoutFeelKey: String
        switch month {
        case 12, 1, 2:
            season = L10n.tr("winter"); baseline = 6
            withFeelKey = "a %@ winter’s day"; withoutFeelKey = "a winter’s day"
        case 3...5:
            season = L10n.tr("spring"); baseline = 11
            withFeelKey = "a %@ spring day"; withoutFeelKey = "a spring day"
        case 6...8:
            season = L10n.tr("summer"); baseline = 17
            withFeelKey = "a %@ summer’s day"; withoutFeelKey = "a summer’s day"
        default:
            season = L10n.tr("autumn"); baseline = 11
            withFeelKey = "a %@ autumn day"; withoutFeelKey = "an autumn day"
        }

        let tempC = c.temp_out_f.map { ($0 - 32) * 5 / 9 }
        var feel = ""
        if let t = tempC {
            let diff = t - baseline
            if diff >= 3 {
                feel = L10n.tr("warmer than usual")
            } else if diff <= -3 {
                feel = L10n.tr("colder than usual")
            } else {
                feel = temperatureWord(t).lowercased()
            }
        }

        var extras: [String] = []
        let rate = c.rain_rate ?? 0
        let wind = c.wind_mph ?? 0
        if rate > 0 {
            extras.append(L10n.tr("wet"))
        } else if (c.hum_out ?? 0) >= 85 {
            extras.append(L10n.tr("damp"))
        }
        if wind >= 15 {
            extras.append(L10n.tr("windy"))
        } else if wind >= 8 {
            extras.append(L10n.tr("breezy"))
        }
        if rate == 0 && (c.solar_wm2 ?? 0) > 250 {
            extras.append(L10n.tr("sunny"))
        }

        var text = feel.isEmpty ? L10n.tr(withoutFeelKey) : L10n.tr(withFeelKey, feel)
        if !extras.isEmpty {
            text += ", " + extras.joined(separator: L10n.tr(" and "))
        }
        return text.capitalizedFirst + "."
    }

    static func patterns(_ c: Current, history: History?, forecast: Forecast?, units: Units) -> [Pattern] {
        var out: [Pattern] = []
        let tempC = c.temp_out_f.map { ($0 - 32) * 5 / 9 }
        let dewC = c.dew_f.map { ($0 - 32) * 5 / 9 }
        let rh = c.hum_out ?? 0
        let wind = c.wind_mph ?? 0
        let gust = c.gust_mph ?? 0
        let rate = c.rain_rate ?? 0
        let uv = c.uvi ?? 0
        let pressure = c.pressure_inhg
        let pressureTrend = change(history, "pressure_inhg", hours: 3)
        let tempTrend = change(history, "temp_out_f", hours: 3).map { $0 * 5 / 9 }
        let hour = Calendar.current.component(.hour, from: Date())
        let night = hour < 6 || hour >= 20

        if let t = tempC, let d = dewC, t - d < 1.5, rh >= 92, wind < 5 {
            out.append(Pattern(icon: "cloud.fog.fill", title: L10n.tr("Fog or mist likely"),
                               explanation: L10n.tr("Air is nearly saturated. Mist or fog likely, especially at dawn.")))
        }
        if let t = tempC, t <= 0 {
            out.append(Pattern(icon: "snowflake", title: L10n.tr("Freezing"),
                               explanation: L10n.tr("Puddles and roads may ice over.")))
        } else if let t = tempC, t <= 2, wind < 5, rate == 0 {
            out.append(Pattern(icon: "snowflake", title: L10n.tr("Frost risk"),
                               explanation: L10n.tr("Calm and cold. Frost likely on grass and cars.")))
        }
        if let p = pressureTrend {
            if p <= -0.1 {
                out.append(Pattern(icon: "gauge.medium", title: L10n.tr("Weather changing fast"),
                                   explanation: L10n.tr("Pressure dropped over 0.1 inHg in 3 hours. Strong wind or rain may follow.")))
            } else if p <= -0.05 {
                out.append(Pattern(icon: "gauge.medium", title: L10n.tr("Pressure falling"),
                                   explanation: L10n.tr("Often means cloud and rain within a day.")))
            } else if p >= 0.05 {
                out.append(Pattern(icon: "gauge.medium", title: L10n.tr("Pressure rising"),
                                   explanation: L10n.tr("Weather is settling and clearing.")))
            }
        }
        if let p = pressure, p < 29.5 {
            out.append(Pattern(icon: "cloud.bolt.rain.fill", title: L10n.tr("Low pressure"),
                               explanation: L10n.tr("Usually brings cloud, wind and rain.")))
        }
        if let p = pressure, p > 30.2, rh < 60 {
            out.append(Pattern(icon: "sun.max.fill", title: L10n.tr("Settled, dry weather"),
                               explanation: L10n.tr("High pressure keeps skies clear and winds light.")))
        }
        if let t = tempTrend {
            if t >= 3 {
                out.append(Pattern(icon: "thermometer.sun.fill", title: L10n.tr("Warming up"),
                                   explanation: L10n.tr("Temperature has risen fast. Skies may be clearing.")))
            } else if t <= -3 {
                out.append(Pattern(icon: "thermometer.snowflake", title: L10n.tr("Cooling down"),
                                   explanation: L10n.tr("Temperature has dropped fast. A colder air mass may be arriving.")))
            }
        }
        if rate > 0 && rate < 0.1 {
            out.append(Pattern(icon: "cloud.drizzle.fill", title: L10n.tr("Light rain"),
                               explanation: L10n.tr("Rarely lasts long, but will wet you.")))
        }
        if rate >= 0.2 {
            out.append(Pattern(icon: "cloud.heavyrain.fill", title: L10n.tr("Heavy rain"),
                               explanation: L10n.tr("Expect puddles and slippery roads.")))
        }
        if rate > 0 && gust >= 25 {
            out.append(Pattern(icon: "wind", title: L10n.tr("Wind-driven rain"),
                               explanation: L10n.tr("Rain is blowing sideways. Covered paths stay drier.")))
        }
        if rate == 0 && (c.rain_daily ?? 0) > 0 {
            out.append(Pattern(icon: "drop.fill", title: L10n.tr("Showers have passed"),
                               explanation: L10n.tr("Not raining now, but the ground is still wet.")))
        }
        if rh >= 85 && rate == 0 {
            out.append(Pattern(icon: "humidity.fill", title: L10n.tr("Damp air"),
                               explanation: L10n.tr("Drizzle possible. Washing will be slow to dry.")))
        }
        if let d = dewC, d >= 18 {
            out.append(Pattern(icon: "thermometer.sun.fill", title: L10n.tr("Sticky air"),
                               explanation: L10n.tr("Feels oppressive, even at moderate temperatures.")))
        }
        if let d = dewC, d < 0 {
            out.append(Pattern(icon: "snowflake", title: L10n.tr("Very dry, cold air"),
                               explanation: L10n.tr("Skin and lips dry out. Static is more likely.")))
        }
        if gust - wind >= 12 {
            out.append(Pattern(icon: "wind", title: L10n.tr("Gusty"),
                               explanation: L10n.tr("Gusts are much stronger than the average wind.")))
        }
        if wind >= 25 {
            out.append(Pattern(icon: "wind", title: L10n.tr("Windy"),
                               explanation: L10n.tr("Secure bins, furniture and washing.")))
        }
        if wind >= 39 {
            out.append(Pattern(icon: "exclamationmark.triangle.fill", title: L10n.tr("Gale"),
                               explanation: L10n.tr("Branches and loose items at risk. Avoid exposed places.")))
        }
        if wind < 1 && night && rate == 0 {
            out.append(Pattern(icon: "moon.stars.fill", title: L10n.tr("Still night"),
                               explanation: L10n.tr("Heat escapes quickly. Nights may be colder than forecast.")))
        }
        if let t = tempC, t >= 25, rh >= 60 {
            out.append(Pattern(icon: "sun.max.fill", title: L10n.tr("Muggy and warm"),
                               explanation: L10n.tr("Feels hotter than the thermometer says.")))
        } else if let t = tempC, t >= 28 {
            out.append(Pattern(icon: "sun.max.fill", title: L10n.tr("Hot"),
                               explanation: L10n.tr("Drink water and stay in the shade.")))
        } else if let t = tempC, t >= 25, rh < 40 {
            out.append(Pattern(icon: "flame.fill", title: L10n.tr("Hot and dry"),
                               explanation: L10n.tr("Plants and grass dry out fast. Watch fire risk.")))
        }
        if rh < 35 && wind >= 15 {
            out.append(Pattern(icon: "wind", title: L10n.tr("Dry and windy"),
                               explanation: L10n.tr("Plants and skin dry out quickly.")))
        }
        if uv >= 6 {
            out.append(Pattern(icon: "sun.max.trianglebadge.exclamationmark", title: L10n.tr("Strong sun"),
                               explanation: L10n.tr("Can burn in under half an hour. Use sunscreen.")))
        }
        if let f = forecast {
            if (f.hours.prefix(3).map(\.precip_prob).max() ?? 0) >= 50 && rate == 0 {
                out.append(Pattern(icon: "cloud.rain", title: L10n.tr("Rain coming"),
                                   explanation: L10n.tr("Good chance of rain in the next few hours.")))
            }
            let coldest = f.hours.prefix(12).map(\.temp).min() ?? 10
            if coldest <= 2 && !out.contains(where: { $0.title == L10n.tr("Frost risk") }) {
                out.append(Pattern(icon: "snowflake", title: L10n.tr("Frost later"),
                                   explanation: L10n.tr("Down to about %@ in the next 12 hours.", units.tempC(coldest))))
            }
        }
        return out
    }

    static func forecastNotes(_ f: Forecast, units: Units, windWords: Bool, accuracy: Accuracy?) -> [Pattern] {
        var out: [Pattern] = []
        guard let first = f.hours.first, let last = f.hours.last else { return out }

        let delta = last.temp - first.temp
        let tempText: String
        if abs(delta) < 2 {
            tempText = L10n.tr("Steady around %@.", units.tempC(first.temp))
        } else if delta > 0 {
            tempText = L10n.tr("Rising from %@ to %@.", units.tempC(first.temp), units.tempC(last.temp))
        } else {
            tempText = L10n.tr("Falling from %@ to %@.", units.tempC(first.temp), units.tempC(last.temp))
        }
        out.append(Pattern(icon: "thermometer.medium", title: L10n.tr("Temperature over 24 hours"), explanation: tempText))

        if let start = f.hours.first(where: { $0.precip_prob >= 50 }) {
            let run = Array(f.hours.drop(while: { $0.target_ts != start.target_ts }).prefix(while: { $0.precip_prob >= 40 }))
            let endTs = (run.last?.target_ts ?? start.target_ts) + 3600
            let snow = run.filter { $0.condition == "snowy" }
            let wintry = run.filter { $0.condition == "snowy" || $0.condition == "snowy-rainy" }
            let icon: String
            let title: String
            if !wintry.isEmpty && wintry.count * 2 >= run.count {
                let allSnow = snow.count * 2 >= wintry.count
                icon = allSnow ? "cloud.snow.fill" : "cloud.sleet.fill"
                title = allSnow ? L10n.tr("Snow likely") : L10n.tr("Sleet or snow likely")
            } else {
                icon = "cloud.rain.fill"
                title = L10n.tr("Rain likely")
            }
            out.append(Pattern(icon: icon, title: title,
                               explanation: L10n.tr("Most likely from %@ to %@.", clock(start.target_ts), clock(endTs))))
        } else if let peak = f.hours.max(by: { $0.precip_prob < $1.precip_prob }), peak.precip_prob >= 25 {
            let wintry = peak.condition == "snowy" || peak.condition == "snowy-rainy"
            let icon = wintry ? (peak.condition == "snowy" ? "cloud.snow.fill" : "cloud.sleet.fill") : "cloud.rain"
            let title = wintry
                ? L10n.tr(peak.condition == "snowy" ? "Snow possible" : "Sleet possible")
                : L10n.tr("Rain possible")
            out.append(Pattern(icon: icon, title: title,
                               explanation: L10n.tr("Up to %lld%% at %@.", peak.precip_prob, clock(peak.target_ts))))
        } else {
            out.append(Pattern(icon: "sun.max.fill", title: L10n.tr("Dry"),
                               explanation: L10n.tr("No hour above 25% chance of rain.")))
        }

        if let thunder = f.hours.first(where: { $0.condition == "lightning-rainy" }) {
            out.append(Pattern(icon: "cloud.bolt.rain.fill", title: L10n.tr("Thunder possible"),
                               explanation: L10n.tr("Around %@.", clock(thunder.target_ts))))
        }
        if let fog = f.hours.first(where: { $0.condition == "fog" }) {
            out.append(Pattern(icon: "cloud.fog.fill", title: L10n.tr("Fog possible"),
                               explanation: L10n.tr("Around %@.", clock(fog.target_ts))))
        }

        if let windy = f.hours.compactMap({ h in h.wind.map { (speed: $0, hour: h) } }).max(by: { $0.speed < $1.speed }) {
            let mph = windy.speed * 2.23694
            let dir = windy.hour.bearing.map { L10n.tr(" from the %@", Compass.label($0, words: windWords)) } ?? ""
            out.append(Pattern(icon: "wind", title: L10n.tr("Strongest wind"),
                               explanation: L10n.tr("%@%@, about %@.", windWord(mph).capitalizedFirst, dir, units.windMph(mph))))
        }

        if let p1 = first.pressure, let p2 = last.pressure {
            let change = (p2 - p1) / 33.8639
            if change <= -0.1 {
                out.append(Pattern(icon: "gauge.medium", title: L10n.tr("Pressure falling"),
                                   explanation: L10n.tr("Weather may turn unsettled.")))
            } else if change >= 0.1 {
                out.append(Pattern(icon: "gauge.medium", title: L10n.tr("Pressure rising"),
                                   explanation: L10n.tr("Weather should settle.")))
            }
        }

        if let frost = f.hours.prefix(12).first(where: { $0.temp <= 2 }) {
            out.append(Pattern(icon: "snowflake", title: L10n.tr("Frost possible"),
                               explanation: L10n.tr("Down to about %@ around %@.", units.tempC(frost.temp), clock(frost.target_ts))))
        }

        if let mae = accuracy?.temperature["1-3h"]?.mae_c {
            let value = units.temp == .fahrenheit ? mae * 9 / 5 : mae
            out.append(Pattern(icon: "checkmark.seal", title: L10n.tr("How reliable"),
                               explanation: String(format: L10n.tr("Recent forecasts for the next 3 hours were off by about %.1f%@."), value, units.temp.rawValue)))
        } else {
            out.append(Pattern(icon: "checkmark.seal", title: L10n.tr("How reliable"),
                               explanation: L10n.tr("Still learning. Accuracy appears once forecasts have been checked.")))
        }
        return out
    }

    static func temperatureWord(_ celsius: Double) -> String {
        switch celsius {
        case ..<0: return L10n.tr("Freezing")
        case ..<8: return L10n.tr("Cold")
        case ..<15: return L10n.tr("Cool")
        case ..<22: return L10n.tr("Mild")
        case ..<28: return L10n.tr("Warm")
        default: return L10n.tr("Hot")
        }
    }

    static func windWord(_ mph: Double) -> String {
        switch mph {
        case ..<8: return L10n.tr("light breeze")
        case ..<19: return L10n.tr("moderate breeze")
        case ..<39: return L10n.tr("strong wind")
        default: return L10n.tr("gale")
        }
    }

    private static func humidityWord(_ rh: Double) -> String {
        switch rh {
        case ..<30: return L10n.tr("dry")
        case ..<60: return L10n.tr("comfortable")
        case ..<75: return L10n.tr("humid")
        default: return L10n.tr("very humid")
        }
    }

    private static func rainIntensity(_ rate: Double) -> String {
        switch rate {
        case ..<0.1: return L10n.tr("lightly")
        case ..<0.2: return L10n.tr("steadily")
        default: return L10n.tr("heavily")
        }
    }

    private static func change(_ history: History?, _ metric: String, hours: Double) -> Double? {
        let points = (history?.points ?? []).compactMap { p -> (Int, Double)? in
            p.metrics[metric]?.avg.map { (p.t, $0) }
        }
        guard let latest = points.last,
              let earlier = points.filter({ $0.0 <= latest.0 - Int(hours * 3600) }).last else { return nil }
        return latest.1 - earlier.1
    }

    private static func clock(_ ts: Int) -> String {
        let f = DateFormatter()
        f.locale = AppLanguage.saved.locale
        f.timeStyle = .short
        f.dateStyle = .none
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }
}

private extension String {
    var capitalizedFirst: String {
        prefix(1).uppercased() + dropFirst()
    }
}
