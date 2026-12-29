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
        switch month {
        case 12, 1, 2: season = "winter"; baseline = 6
        case 3...5: season = "spring"; baseline = 11
        case 6...8: season = "summer"; baseline = 17
        default: season = "autumn"; baseline = 11
        }

        let tempC = c.temp_out_f.map { ($0 - 32) * 5 / 9 }
        var adjective = ""
        if let t = tempC {
            let diff = t - baseline
            if diff >= 3 {
                adjective = "warmer than usual "
            } else if diff <= -3 {
                adjective = "colder than usual "
            } else {
                adjective = temperatureWord(t).lowercased() + " "
            }
        }

        var extras: [String] = []
        let rate = c.rain_rate ?? 0
        let wind = c.wind_mph ?? 0
        if rate > 0 {
            extras.append("wet")
        } else if (c.hum_out ?? 0) >= 85 {
            extras.append("damp")
        }
        if wind >= 15 {
            extras.append("windy")
        } else if wind >= 8 {
            extras.append("breezy")
        }
        if rate == 0 && (c.solar_wm2 ?? 0) > 250 {
            extras.append("sunny")
        }

        let firstWord = adjective.isEmpty ? season : adjective
        let article = "aeiou".contains(firstWord.first ?? "x") ? "An" : "A"
        var text = "\(article) \(adjective)\(season)'s day"
        if !extras.isEmpty {
            text += ", " + extras.joined(separator: " and ")
        }
        return text + "."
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
            out.append(Pattern(icon: "cloud.fog.fill", title: "Fog or mist likely",
                               explanation: "Air is nearly saturated. Mist or fog likely, especially at dawn."))
        }
        if let t = tempC, t <= 0 {
            out.append(Pattern(icon: "snowflake", title: "Freezing",
                               explanation: "Puddles and roads may ice over."))
        } else if let t = tempC, t <= 2, wind < 5, rate == 0 {
            out.append(Pattern(icon: "snowflake", title: "Frost risk",
                               explanation: "Calm and cold. Frost likely on grass and cars."))
        }
        if let p = pressureTrend {
            if p <= -0.1 {
                out.append(Pattern(icon: "gauge.medium", title: "Weather changing fast",
                                   explanation: "Pressure dropped over 0.1 inHg in 3 hours. Strong wind or rain may follow."))
            } else if p <= -0.05 {
                out.append(Pattern(icon: "gauge.medium", title: "Pressure falling",
                                   explanation: "Often means cloud and rain within a day."))
            } else if p >= 0.05 {
                out.append(Pattern(icon: "gauge.medium", title: "Pressure rising",
                                   explanation: "Weather is settling and clearing."))
            }
        }
        if let p = pressure, p < 29.5 {
            out.append(Pattern(icon: "cloud.bolt.rain.fill", title: "Low pressure",
                               explanation: "Usually brings cloud, wind and rain."))
        }
        if let p = pressure, p > 30.2, rh < 60 {
            out.append(Pattern(icon: "sun.max.fill", title: "Settled, dry weather",
                               explanation: "High pressure keeps skies clear and winds light."))
        }
        if let t = tempTrend {
            if t >= 3 {
                out.append(Pattern(icon: "thermometer.sun.fill", title: "Warming up",
                                   explanation: "Temperature has risen fast. Skies may be clearing."))
            } else if t <= -3 {
                out.append(Pattern(icon: "thermometer.snowflake", title: "Cooling down",
                                   explanation: "Temperature has dropped fast. A colder air mass may be arriving."))
            }
        }
        if rate > 0 && rate < 0.1 {
            out.append(Pattern(icon: "cloud.drizzle.fill", title: "Light rain",
                               explanation: "Rarely lasts long, but will wet you."))
        }
        if rate >= 0.2 {
            out.append(Pattern(icon: "cloud.heavyrain.fill", title: "Heavy rain",
                               explanation: "Expect puddles and slippery roads."))
        }
        if rate > 0 && gust >= 25 {
            out.append(Pattern(icon: "wind", title: "Wind-driven rain",
                               explanation: "Rain is blowing sideways. Covered paths stay drier."))
        }
        if rate == 0 && (c.rain_daily ?? 0) > 0 {
            out.append(Pattern(icon: "drop.fill", title: "Showers have passed",
                               explanation: "Not raining now, but the ground is still wet."))
        }
        if rh >= 85 && rate == 0 {
            out.append(Pattern(icon: "humidity.fill", title: "Damp air",
                               explanation: "Drizzle possible. Washing will be slow to dry."))
        }
        if let d = dewC, d >= 18 {
            out.append(Pattern(icon: "thermometer.sun.fill", title: "Sticky air",
                               explanation: "Feels oppressive, even at moderate temperatures."))
        }
        if let d = dewC, d < 0 {
            out.append(Pattern(icon: "snowflake", title: "Very dry, cold air",
                               explanation: "Skin and lips dry out. Static is more likely."))
        }
        if gust - wind >= 12 {
            out.append(Pattern(icon: "wind", title: "Gusty",
                               explanation: "Gusts are much stronger than the average wind."))
        }
        if wind >= 25 {
            out.append(Pattern(icon: "wind", title: "Windy",
                               explanation: "Secure bins, furniture and washing."))
        }
        if wind >= 39 {
            out.append(Pattern(icon: "exclamationmark.triangle.fill", title: "Gale",
                               explanation: "Branches and loose items at risk. Avoid exposed places."))
        }
        if wind < 1 && night && rate == 0 {
            out.append(Pattern(icon: "moon.stars.fill", title: "Still night",
                               explanation: "Heat escapes quickly. Nights may be colder than forecast."))
        }
        if let t = tempC, t >= 25, rh >= 60 {
            out.append(Pattern(icon: "sun.max.fill", title: "Muggy and warm",
                               explanation: "Feels hotter than the thermometer says."))
        } else if let t = tempC, t >= 28 {
            out.append(Pattern(icon: "sun.max.fill", title: "Hot",
                               explanation: "Drink water and stay in the shade."))
        } else if let t = tempC, t >= 25, rh < 40 {
            out.append(Pattern(icon: "flame.fill", title: "Hot and dry",
                               explanation: "Plants and grass dry out fast. Watch fire risk."))
        }
        if rh < 35 && wind >= 15 {
            out.append(Pattern(icon: "wind", title: "Dry and windy",
                               explanation: "Plants and skin dry out quickly."))
        }
        if uv >= 6 {
            out.append(Pattern(icon: "sun.max.trianglebadge.exclamationmark", title: "Strong sun",
                               explanation: "Can burn in under half an hour. Use sunscreen."))
        }
        if let f = forecast {
            if (f.hours.prefix(3).map(\.precip_prob).max() ?? 0) >= 50 && rate == 0 {
                out.append(Pattern(icon: "cloud.rain", title: "Rain coming",
                                   explanation: "Good chance of rain in the next few hours."))
            }
            let coldest = f.hours.prefix(12).map(\.temp).min() ?? 10
            if coldest <= 2 && !out.contains(where: { $0.title == "Frost risk" }) {
                out.append(Pattern(icon: "snowflake", title: "Frost later",
                                   explanation: "Down to about \(units.tempC(coldest)) in the next 12 hours."))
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
            tempText = "Steady around \(units.tempC(first.temp))."
        } else if delta > 0 {
            tempText = "Rising from \(units.tempC(first.temp)) to \(units.tempC(last.temp))."
        } else {
            tempText = "Falling from \(units.tempC(first.temp)) to \(units.tempC(last.temp))."
        }
        out.append(Pattern(icon: "thermometer.medium", title: "Temperature over 24 hours", explanation: tempText))

        if let start = f.hours.first(where: { $0.precip_prob >= 50 }) {
            let run = f.hours.drop(while: { $0.target_ts != start.target_ts }).prefix(while: { $0.precip_prob >= 40 })
            let endTs = (run.last?.target_ts ?? start.target_ts) + 3600
            out.append(Pattern(icon: "cloud.rain.fill", title: "Rain likely",
                               explanation: "Most likely from \(clock(start.target_ts)) to \(clock(endTs))."))
        } else if let peak = f.hours.max(by: { $0.precip_prob < $1.precip_prob }), peak.precip_prob >= 25 {
            out.append(Pattern(icon: "cloud.rain", title: "Rain possible",
                               explanation: "Up to \(peak.precip_prob)% at \(clock(peak.target_ts))."))
        } else {
            out.append(Pattern(icon: "sun.max.fill", title: "Dry",
                               explanation: "No hour above 25% chance of rain."))
        }

        if let windy = f.hours.compactMap({ h in h.wind.map { (speed: $0, hour: h) } }).max(by: { $0.speed < $1.speed }) {
            let mph = windy.speed * 2.23694
            let dir = windy.hour.bearing.map { " from the \(Compass.label($0, words: windWords))" } ?? ""
            out.append(Pattern(icon: "wind", title: "Strongest wind",
                               explanation: "\(windWord(mph).capitalizedFirst)\(dir), about \(units.windMph(mph))."))
        }

        if let p1 = first.pressure, let p2 = last.pressure {
            let change = (p2 - p1) / 33.8639
            if change <= -0.1 {
                out.append(Pattern(icon: "gauge.medium", title: "Pressure falling",
                                   explanation: "Weather may turn unsettled."))
            } else if change >= 0.1 {
                out.append(Pattern(icon: "gauge.medium", title: "Pressure rising",
                                   explanation: "Weather should settle."))
            }
        }

        if let frost = f.hours.prefix(12).first(where: { $0.temp <= 2 }) {
            out.append(Pattern(icon: "snowflake", title: "Frost possible",
                               explanation: "Down to about \(units.tempC(frost.temp)) around \(clock(frost.target_ts))."))
        }

        if let mae = accuracy?.temperature["1-3h"]?.mae_c {
            let value = units.temp == .fahrenheit ? mae * 9 / 5 : mae
            out.append(Pattern(icon: "checkmark.seal", title: "How reliable",
                               explanation: String(format: "Recent forecasts for the next 3 hours were off by about %.1f%@.", value, units.temp.rawValue)))
        } else {
            out.append(Pattern(icon: "checkmark.seal", title: "How reliable",
                               explanation: "Still learning. Accuracy appears once forecasts have been checked."))
        }
        return out
    }

    static func temperatureWord(_ celsius: Double) -> String {
        switch celsius {
        case ..<0: return "Freezing"
        case ..<8: return "Cold"
        case ..<15: return "Cool"
        case ..<22: return "Mild"
        case ..<28: return "Warm"
        default: return "Hot"
        }
    }

    static func windWord(_ mph: Double) -> String {
        switch mph {
        case ..<8: return "light breeze"
        case ..<19: return "moderate breeze"
        case ..<39: return "strong wind"
        default: return "gale"
        }
    }

    private static func humidityWord(_ rh: Double) -> String {
        switch rh {
        case ..<30: return "dry"
        case ..<60: return "comfortable"
        case ..<75: return "humid"
        default: return "very humid"
        }
    }

    private static func rainIntensity(_ rate: Double) -> String {
        switch rate {
        case ..<0.1: return "lightly"
        case ..<0.2: return "steadily"
        default: return "heavily"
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
