import Charts
import SwiftUI

struct ForecastView: View {
    @ObservedObject var store: WeatherStore
    @AppStorage(UnitKey.temp) private var tempUnit = TempUnit.fahrenheit.rawValue
    @AppStorage(UnitKey.wind) private var windUnit = WindUnit.mph.rawValue
    @AppStorage(UnitKey.rain) private var rainUnit = RainUnit.inches.rawValue

    private var units: Units {
        Units(temp: tempUnit, pressure: PressureUnit.inHg.rawValue, wind: windUnit, rain: rainUnit)
    }

    @AppStorage(DisplayKey.windDirection) private var windDirection = "words"
    @State private var showInfo = false
    @State private var verifyVariable = "temperature"
    @State private var verifySelectedDate: Date?

    var body: some View {
        NavigationStack {
            WeatherPage(title: "Forecast", condition: store.skyCondition, isRoot: true, onRefresh: {
                await store.loadForecast()
                await store.loadAccuracy()
            }) {
                if let f = store.forecast, !f.hours.isEmpty {
                    summary(f)
                    rainTimingCard(f)
                    notesCard(f)
                    hourlyCard(f.hours)
                    dailyCard(f.days)
                    precipitationCard(f.hours)
                    verifyCard
                    accuracyCard
                    NavigationLink {
                        HowForecastView(condition: store.skyCondition)
                    } label: {
                        Card {
                            HStack(spacing: 12) {
                                Image(systemName: "list.bullet.rectangle").font(.title3).frame(width: 28)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(L10n.tr("How this forecast was made")).font(.subheadline.weight(.semibold))
                                    Text(L10n.tr("Inputs, corrections and accuracy, hour by hour")).font(.footnote).foregroundStyle(.white.opacity(0.8))
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.white.opacity(0.6))
                            }
                            .foregroundStyle(.white)
                        }
                    }
                    .buttonStyle(.plain)
                    Text(issuedText(f.issued))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.top, 4)
                } else {
                    Card {
                        VStack(spacing: 10) {
                            ProgressView().tint(.white)
                            Text(L10n.tr("The forecast is being prepared. It updates every hour once the station has a full hour of readings."))
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.8))
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .padding(.top, 40)
                }
            }
        }
    }

    private func notesCard(_ f: Forecast) -> some View {
        let items = Explainer.forecastNotes(f, units: units, windWords: windDirection == "words", accuracy: store.accuracy)
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    sectionLabel("What the forecast says", icon: "text.alignleft")
                    Spacer()
                    Button { showInfo = true } label: {
                        Image(systemName: "info.circle").font(.title3)
                    }
                    .buttonStyle(.plain)
                }
                ForEach(Array(items.enumerated()), id: \.element.id) { index, p in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: p.icon).font(.title3).frame(width: 28)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(p.title).font(.subheadline.weight(.semibold))
                            Text(p.explanation).font(.footnote).foregroundStyle(.white.opacity(0.8))
                        }
                    }
                    .foregroundStyle(.white)
                    if index < items.count - 1 {
                        Divider().overlay(Color.white.opacity(0.2))
                    }
                }
            }
        }
        .sheet(isPresented: $showInfo) {
            InsightSheet(title: L10n.tr("Forecast"), insight: forecastGuide)
        }
    }

    private var forecastGuide: Insight {
        Insight(
            what: L10n.tr("Your forecast is worked out on your Raspberry Pi, from your station's own readings. It is a statistical model, not a full weather simulation, so think of it as a very good pattern-spotter for your location."),
            status: "",
            detail: "",
            guide: [
                GuideRow(range: L10n.tr("1. Readings"), meaning: L10n.tr("Temperature, pressure, humidity, wind, rain and sunshine are logged every minute and averaged each hour.")),
                GuideRow(range: L10n.tr("2. Patterns"), meaning: L10n.tr("The last 30 days show how the weather is moving: pressure trends, temperature swings, wind changes and the time of day.")),
                GuideRow(range: L10n.tr("3. Models"), meaning: L10n.tr("About 16 separate models each predict one thing, such as temperature in 6 hours or the chance of rain. They are decision-tree models (gradient boosting), trained on roughly ten years of weather records from around 230 airports worldwide.")),
                GuideRow(range: L10n.tr("4. Self-check"), meaning: L10n.tr("Every forecast is compared with what the station measured. Small corrections are learned for your site, such as a garden that runs colder than the airport.")),
                GuideRow(range: L10n.tr("Hourly rain chance"), meaning: L10n.tr("The estimated chance that some rain falls near the station in that hour. It is a probability, not a promise.")),
                GuideRow(range: L10n.tr("How smart is it?"), meaning: L10n.tr("Smarter than a simple 'tomorrow looks like today' guess, because it learns from your station. Not as smart as national forecasts, which use radar, satellites and supercomputers.")),
                GuideRow(range: L10n.tr("Where it's strongest"), meaning: L10n.tr("The next 12 hours. Beyond a day it gets less certain and leans on typical weather for the time of year.")),
                GuideRow(range: L10n.tr("Accuracy"), meaning: L10n.tr("The 'How reliable' line shows how far off past forecasts were. It says 'Still learning' until enough forecasts have been checked.")),
                GuideRow(range: L10n.tr("Quoted figures"), meaning: L10n.tr("The model's original tests showed temperatures off by about 1–2°C over the next 12 hours. Your station's own numbers appear in the Accuracy card as they're measured.")),
                GuideRow(range: L10n.tr("Model credit"), meaning: L10n.tr("The local forecast model is ported from Local Weather Forecast by Leonard Pitzu and contributors (MIT).")),
            ]
        )
    }

    private func summary(_ f: Forecast) -> some View {
        let rain = f.hours.first { $0.precip_prob >= 50 }
        let text: String
        if let rain {
            text = L10n.tr("Rain is likely from %@.", clock(rain.target_ts))
        } else if f.hours.contains(where: { $0.precip_prob >= 30 }) {
            text = L10n.tr("There's a chance of rain later today.")
        } else {
            text = L10n.tr("No rain expected in the next 24 hours.")
        }
        let temps = f.hours.map(\.temp)
        let strongest = f.hours.compactMap(\.wind).max()
        return Card {
            VStack(alignment: .leading, spacing: 6) {
                Text(text).font(.title3.weight(.semibold))
                Text(L10n.tr("High %@, low %@ over the next 24 hours.", units.tempC(temps.max()), units.tempC(temps.min())))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
                if let strongest {
                    Text(L10n.tr("Strongest wind around %@.", units.windMph(strongest * 2.23694)))
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
        }
    }

    private func hourlyCard(_ hours: [ForecastHour]) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                sectionLabel("Hourly forecast", icon: "clock")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 18) {
                        ForEach(Array(hours.enumerated()), id: \.element.id) { index, h in
                            VStack(spacing: 8) {
                                Text(index == 0 ? L10n.tr("Now") : hourShort(h.target_ts))
                                    .font(.footnote.weight(.semibold))
                                Image(systemName: Condition.symbol(h.condition))
                                    .symbolRenderingMode(.multicolor)
                                    .font(.title2)
                                    .frame(height: 28)
                                Text(precipLabel(h.precip_prob, h.condition))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.cyan)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.65)
                                    .frame(width: 58)
                                Text(units.tempC(h.temp))
                                    .font(.body.weight(.semibold))
                            }
                            .frame(width: 58)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private func dailyCard(_ days: [ForecastDay]) -> some View {
        let gmin = days.map(\.tmin).min() ?? 0
        let gmax = days.map(\.tmax).max() ?? 1
        let span = max(gmax - gmin, 1)
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                sectionLabel("3-day forecast", icon: "calendar")
                ForEach(Array(days.enumerated()), id: \.element.id) { index, d in
                    HStack(spacing: 6) {
                        Text(index == 0 ? L10n.tr("Today") : dayName(d))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(width: 92, alignment: .leading)
                        Image(systemName: Condition.symbol(d.condition))
                            .symbolRenderingMode(.multicolor)
                            .frame(width: 22)
                        Text(precipLabel(d.precip_prob, d.condition))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.cyan)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                            .frame(width: 56, alignment: .leading)
                        Text(units.tempC(d.tmin))
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(width: 38, alignment: .trailing)
                        GeometryReader { geo in
                            let start = (d.tmin - gmin) / span
                            let width = (d.tmax - d.tmin) / span
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.25)).frame(height: 5)
                                Capsule()
                                    .fill(LinearGradient(colors: [.cyan, .green, .yellow], startPoint: .leading, endPoint: .trailing))
                                    .frame(width: max(geo.size.width * width, 6), height: 5)
                                    .offset(x: geo.size.width * start)
                            }
                            .frame(maxHeight: .infinity)
                        }
                        .frame(height: 22)
                        Text(units.tempC(d.tmax))
                            .frame(width: 38, alignment: .leading)
                    }
                    .font(.body)
                    .foregroundStyle(.white)
                    if index < days.count - 1 {
                        Divider().overlay(Color.white.opacity(0.2))
                    }
                }
                Text(L10n.tr("Rain chance is the chance of rain at some point during the whole day."))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
    }

    private func precipitationCard(_ hours: [ForecastHour]) -> some View {
        let peak = hours.map(\.precip_prob).max() ?? 0
        let first = hours.map(\.target_ts).min() ?? 0
        let last = hours.map(\.target_ts).max() ?? 0
        // Leave room at both ends so the axis labels never get clipped by the card edge.
        let domainStart = Date(timeIntervalSince1970: TimeInterval(first - 7200))
        let domainEnd = Date(timeIntervalSince1970: TimeInterval(last + 7200))
        // Anchor the ticks to the first forecast hour, so no bars are left unlabelled
        // before the first 3-hourly grid line (midnight may fall part-way through).
        let grid = stride(from: first, through: last, by: 3 * 3600)
            .map { Date(timeIntervalSince1970: TimeInterval($0)) }
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                sectionLabel("Precipitation chance", icon: "drop.fill")
                Text(peak >= 10
                     ? L10n.tr("Up to %lld%% in any single hour over the next 24 hours.", peak)
                     : L10n.tr("Dry for the next 24 hours."))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
                Chart(hours) { h in
                    BarMark(
                        x: .value("Time", Date(timeIntervalSince1970: TimeInterval(h.target_ts))),
                        y: .value("Chance", h.precip_prob),
                        width: .fixed(7)
                    )
                    .foregroundStyle(
                        LinearGradient(colors: [.cyan, .cyan.opacity(0.55)],
                                       startPoint: .top, endPoint: .bottom)
                    )
                    .cornerRadius(3)
                }
                .chartXScale(domain: domainStart...domainEnd)
                .chartYScale(domain: 0...100)
                .chartPlotStyle { plotArea in plotArea.clipped() }
                .chartYAxis {
                    AxisMarks(position: .leading, values: [0, 50, 100]) { value in
                        AxisGridLine().foregroundStyle(.white.opacity(0.15))
                        AxisValueLabel { if let v = value.as(Int.self) { Text("\(v)%") } }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: grid) { value in
                        if let date = value.as(Date.self) {
                            AxisValueLabel { Text(hour24(date)) }
                        }
                    }
                }
                .frame(height: 120)
            }
        }
    }

    private func rainTimingCard(_ f: Forecast) -> some View {
        let hours = Array(f.hours.prefix(24))
        let text: String
        if let w = Explainer.rainWindow(hours) {
            text = L10n.tr("Most likely from %@ until %@, peaking at %lld%% around %@.", clock(w.start.target_ts), clock(w.end.target_ts + 3600), w.peak.precip_prob, clock(w.peak.target_ts))
        } else {
            let peak = hours.max { $0.precip_prob < $1.precip_prob }
            text = L10n.tr("No stretch of 40% or more in the next 24 hours.") + (peak.map { " " + L10n.tr("Highest chance %lld%% at %@.", $0.precip_prob, clock($0.target_ts)) } ?? "")
        }
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                sectionLabel("Rain timing", icon: "cloud.rain.fill")
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.white)
            }
        }
    }

    private var verifyCard: some View {
        let points = store.verify?.points ?? []
        let forecastSeries: [(Date, Double)]
        let measuredSeries: [(Date, Double)]
        let decimals: Int
        let unit: String
        let average: Double?

        switch verifyVariable {
        case "wind":
            forecastSeries = points.compactMap { p in
                p.wind_forecast_ms.map { (Date(timeIntervalSince1970: TimeInterval(p.t)), units.wind.convert($0 * 2.23694)) }
            }
            measuredSeries = points.compactMap { p in
                p.wind_measured_ms.map { (Date(timeIntervalSince1970: TimeInterval(p.t)), units.wind.convert($0 * 2.23694)) }
            }
            decimals = 1
            unit = units.wind.rawValue
            let gaps = points.compactMap { p -> Double? in
                guard let f = p.wind_forecast_ms, let m = p.wind_measured_ms else { return nil }
                return abs(f - m)
            }
            average = gaps.isEmpty ? nil : units.wind.convert((gaps.reduce(0, +) / Double(gaps.count)) * 2.23694)
        case "pressure":
            forecastSeries = points.compactMap { p in
                p.pressure_forecast_hpa.map { (Date(timeIntervalSince1970: TimeInterval(p.t)), units.pressureValueFromSeaLevelHPa($0)) }
            }
            measuredSeries = points.compactMap { p in
                p.pressure_measured_hpa.map { (Date(timeIntervalSince1970: TimeInterval(p.t)), units.pressureValueFromSeaLevelHPa($0)) }
            }
            decimals = units.pressure.digits
            unit = units.pressure.rawValue
            let gaps = points.compactMap { p -> Double? in
                guard let f = p.pressure_forecast_hpa, let m = p.pressure_measured_hpa else { return nil }
                return abs(f - m)
            }
            average = gaps.isEmpty ? nil : units.pressureValueFromSeaLevelHPa(gaps.reduce(0, +) / Double(gaps.count))
        default:
            forecastSeries = points.compactMap { p in
                p.forecast_c.map { (Date(timeIntervalSince1970: TimeInterval(p.t)), units.tempDisplay(celsius: $0)) }
            }
            measuredSeries = points.compactMap { p in
                p.measured_c.map { (Date(timeIntervalSince1970: TimeInterval(p.t)), units.tempDisplay(celsius: $0)) }
            }
            decimals = 1
            unit = units.temp.rawValue
            let gaps = points.compactMap { p -> Double? in
                guard let f = p.forecast_c, let m = p.measured_c else { return nil }
                return abs(f - m)
            }
            let averageC = gaps.isEmpty ? nil : gaps.reduce(0, +) / Double(gaps.count)
            average = averageC.map { units.temp == .fahrenheit ? $0 * 9 / 5 : $0 }
        }
        let series = [
            ChartSeries(id: "forecast", color: .mint, points: forecastSeries.map {
                ChartPoint(date: $0.0, value: $0.1, low: nil, high: nil)
            }),
            ChartSeries(id: "measured", color: .orange, points: measuredSeries.map {
                ChartPoint(date: $0.0, value: $0.1, low: nil, high: nil)
            }),
        ]
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                sectionLabel("Forecast vs measured", icon: "chart.xyaxis.line")
                Picker(L10n.tr("Variable"), selection: $verifyVariable) {
                    Text(L10n.tr("Temperature")).tag("temperature")
                    Text(L10n.tr("Wind")).tag("wind")
                    Text(L10n.tr("Pressure")).tag("pressure")
                }
                .pickerStyle(.segmented)
                .onChange(of: verifyVariable) { _ in verifySelectedDate = nil }
                if forecastSeries.count >= 2 || measuredSeries.count >= 2 {
                    InteractiveLineChart(
                        series: series,
                        band: false,
                        decimals: decimals,
                        minimumPad: chartMinimumPad(for: unit),
                        height: 160,
                        selectedDate: $verifySelectedDate
                    )
                    HStack(spacing: 16) {
                        HStack(spacing: 6) { Capsule().fill(.mint).frame(width: 16, height: 3); Text(L10n.tr("Forecast")) }
                        HStack(spacing: 6) { Capsule().fill(.orange).frame(width: 16, height: 3); Text(L10n.tr("Measured")) }
                    }
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
                    if let selected = verifySelectedDate {
                        let f = nearestValue(forecastSeries, to: selected)
                        let m = nearestValue(measuredSeries, to: selected)
                        HStack(alignment: .firstTextBaseline) {
                            Text(selected, format: .dateTime.weekday(.abbreviated).hour().minute())
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.7))
                            Spacer()
                            Text(L10n.tr("Forecast %@ · Measured %@",
                                         f.map { String(format: "%.\(decimals)f %@", $0, unit) } ?? "—",
                                         m.map { String(format: "%.\(decimals)f %@", $0, unit) } ?? "—"))
                                .font(.caption.weight(.semibold))
                        }
                    }
                    if let average {
                        switch verifyVariable {
                        case "wind":
                            Text(L10n.tr("Over the last 24 hours wind speed was off by about %.1f %@ on average.", average, unit))
                                .font(.footnote)
                                .foregroundStyle(.white.opacity(0.8))
                        case "pressure":
                            Text(L10n.tr("Over the last 24 hours pressure was off by about %@ on average.",
                                         String(format: "%.\(decimals)f %@", average, unit)))
                                .font(.footnote)
                                .foregroundStyle(.white.opacity(0.8))
                        default:
                            Text(L10n.tr("Over the last 24 hours the forecast was off by about %.1f%@ on average.", average, unit))
                                .font(.footnote)
                                .foregroundStyle(.white.opacity(0.8))
                        }
                    }
                    Text(L10n.tr("Pinch to zoom, drag to move around, and tap a point to inspect it. The vertical axis zooms to fit the values."))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                } else {
                    Text(L10n.tr("This chart fills in as forecasts are checked against measurements over the day."))
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
            .foregroundStyle(.white)
        }
    }

    /// Always show the precipitation chance, and name snow/sleet instead of rain.
    private func precipLabel(_ probability: Int, _ condition: String) -> String {
        switch condition {
        case "snowy": return L10n.tr("Snow %lld%%", probability)
        case "snowy-rainy": return L10n.tr("Sleet %lld%%", probability)
        default: return L10n.tr("Rain %lld%%", probability)
        }
    }

    private func nearestValue(_ series: [(Date, Double)], to date: Date) -> Double? {
        series.min(by: {
            abs($0.0.timeIntervalSince(date)) < abs($1.0.timeIntervalSince(date))
        })?.1
    }

    private var accuracyCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                sectionLabel("How accurate is it?", icon: "checkmark.seal")
                if let a = store.accuracy {
                    AccuracyDetails(a: a, units: units)
                    Text(L10n.tr("Checked against your station. Gets more reliable as more forecasts are checked."))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                } else {
                    Text(L10n.tr("Checking forecasts against your station…"))
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
        }
    }

    private func sectionLabel(_ text: String, icon: String) -> some View {
        Label(L10n.tr(text), systemImage: icon)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.white.opacity(0.7))
            .textCase(.uppercase)
    }

    private func clock(_ ts: Int) -> String {
        let f = DateFormatter()
        f.locale = AppLanguage.saved.locale
        f.timeStyle = .short
        f.dateStyle = .none
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }

    private func hourShort(_ ts: Int) -> String {
        let f = DateFormatter()
        f.locale = AppLanguage.saved.locale
        f.setLocalizedDateFormatFromTemplate("ha")
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }

    private func dayName(_ d: ForecastDay) -> String {
        let f = DateFormatter()
        f.locale = AppLanguage.saved.locale
        f.setLocalizedDateFormatFromTemplate("EEEE")
        return f.string(from: d.date)
    }

    private func hour24(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = AppLanguage.saved.locale
        f.dateFormat = "HH"
        return f.string(from: date)
    }

    private func issuedText(_ issued: Int?) -> String {
        guard let issued else { return "" }
        let f = DateFormatter()
        f.locale = AppLanguage.saved.locale
        f.setLocalizedDateFormatFromTemplate("d MMM HH:mm")
        return L10n.tr("Forecast made %@", f.string(from: Date(timeIntervalSince1970: TimeInterval(issued))))
    }
}
