import Charts
import SwiftUI

enum DetailKind: String, Identifiable {
    case temperature, wind, pressure, humidity, rain, uv, indoor

    var id: String { rawValue }

    var title: String {
        switch self {
        case .temperature: return L10n.tr("Temperature")
        case .wind: return L10n.tr("Wind")
        case .pressure: return L10n.tr("Pressure")
        case .humidity: return L10n.tr("Humidity")
        case .rain: return L10n.tr("Rain")
        case .uv: return L10n.tr("UV & Solar")
        case .indoor: return L10n.tr("Indoor")
        }
    }
}

struct MetricDetailView: View {
    let kind: DetailKind
    @ObservedObject var store: WeatherStore
    @AppStorage(UnitKey.temp) private var tempUnit = TempUnit.fahrenheit.rawValue
    @AppStorage(UnitKey.pressure) private var pressureUnit = PressureUnit.inHg.rawValue
    @AppStorage(UnitKey.pressureReference) private var pressureReference = PressureReference.station.rawValue
    @AppStorage(UnitKey.wind) private var windUnit = WindUnit.mph.rawValue
    @AppStorage(UnitKey.rain) private var rainUnit = RainUnit.inches.rawValue

    @AppStorage(DisplayKey.windDirection) private var windDirection = "words"
    @State private var range: HistoryRange = .day
    @State private var history: History?
    @State private var records: StationRecords?
    @State private var loadError: String?
    @State private var showInfo = false

    private var units: Units {
        Units(temp: tempUnit, pressure: pressureUnit, wind: windUnit, rain: rainUnit)
    }

    private var hours: [ForecastHour] { store.forecast?.hours ?? [] }

    private var insight: Insight {
        Insights.make(kind, current: store.current, history: store.recentHistory, units: units)
    }

    var body: some View {
        WeatherPage(title: kind.title, condition: store.skyCondition, onRefresh: { await load() }) {
            if kind == .rain { rainNowCard() }
            insightCard(insight)

            Picker(L10n.tr("Range"), selection: $range) {
                ForEach(HistoryRange.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)

            if let records, records.range == range.rawValue {
                recordsCard(records)
            }

            if let loadError {
                Text(loadError).font(.footnote).foregroundStyle(.orange)
            }

            if let h = history {
                sections(h)
            } else {
                ProgressView().tint(.white).padding(.top, 40)
            }
        }
        .task(id: range) { await load() }
        .sheet(isPresented: $showInfo) {
            InsightSheet(title: kind.title, insight: insight)
        }
    }

    /// At the top of the rain page: whether it is raining right now, and bars of rain rate over
    /// the last 24 hours. Bars only exist for the periods when rain was actually falling.
    private func rainNowCard() -> some View {
        let rate = store.current?.rain_rate ?? 0
        let raining = rate > 0
        let source = store.recentHistory ?? history
        let now = Date()
        let nowTs = Int(now.timeIntervalSince1970)
        let start = now.addingTimeInterval(-26 * 3600)
        let end = now.addingTimeInterval(2 * 3600)
        // Tick every 3 hours starting from the first whole hour in the 24-hour window,
        // so the leftmost part of the chart is labelled too.
        let dataStart = nowTs - 24 * 3600
        let firstTick = ((dataStart + 3599) / 3600) * 3600
        let grid = stride(from: firstTick, through: nowTs, by: 3 * 3600)
            .map { Date(timeIntervalSince1970: TimeInterval($0)) }
        // Combine the 5-minute readings into one bar per hour: the peak rate seen in that hour.
        var hourlyPeak: [Int: Double] = [:]
        for p in source?.points ?? [] {
            guard let r = p.metrics["rain_rate"]?.avg, r > 0 else { continue }
            let hour = (p.t / 3600) * 3600
            hourlyPeak[hour] = max(hourlyPeak[hour] ?? 0, r)
        }
        let bars: [(date: Date, value: Double)] = hourlyPeak.keys.sorted().map { hour in
            (Date(timeIntervalSince1970: TimeInterval(hour)), units.rain.convert(hourlyPeak[hour] ?? 0))
        }
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Label(raining ? L10n.tr("Raining now") : L10n.tr("Not raining now"),
                          systemImage: raining ? "cloud.rain.fill" : "cloud.fill")
                        .font(.headline)
                    Spacer()
                    if raining {
                        Text(units.rainInches(rate, perHour: true))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.cyan)
                    }
                }
                .foregroundStyle(.white)
                if bars.isEmpty {
                    Text(L10n.tr("No rain in the last 24 hours."))
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                } else {
                    HStack {
                        Text(L10n.tr("Rain in the last 24 hours"))
                        Spacer()
                        Text(units.rain.rawValue + "/h")
                    }
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
                    Chart {
                        ForEach(Array(bars.enumerated()), id: \.offset) { _, bar in
                            BarMark(
                                x: .value("Time", bar.date),
                                y: .value("Rate", bar.value),
                                width: .fixed(7)
                            )
                            .foregroundStyle(
                                LinearGradient(colors: [.cyan, .cyan.opacity(0.55)],
                                               startPoint: .top, endPoint: .bottom)
                            )
                            .cornerRadius(3)
                        }
                    }
                    .chartXScale(domain: start...end)
                        .chartYAxis {
                        AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                            AxisGridLine().foregroundStyle(.white.opacity(0.15))
                            AxisValueLabel {
                                if let v = value.as(Double.self) {
                                    Text(String(format: "%.\(units.rain.digits + 1)f", v))
                                }
                            }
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
                    Text(L10n.tr("Bars show the highest rain rate in each hour. No bar means it was dry."))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
        }
    }

    private func windCard(_ h: History) -> some View {
        let words = windDirection == "words"
        let shares = WindRoseData.shares(h)
        let dominant = WindRoseData.dominant(h)
        let now = store.current?.wind_dir
        return Card {
            HStack(alignment: .center, spacing: 16) {
                WindRose(shares: shares, current: now, size: 150)
                VStack(alignment: .leading, spacing: 8) {
                    if let now {
                        Text(L10n.tr("From the %@", Compass.label(now, words: words)))
                            .font(.title3.weight(.semibold))
                        Text(L10n.tr("Blowing towards the %@", Compass.label(now + 180, words: words)))
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.8))
                    } else {
                        Text(L10n.tr("No wind direction yet")).font(.title3.weight(.semibold))
                    }
                    if let dominant {
                        Text(L10n.tr("Mostly from the %@ (%lld%% of this period)", Compass.label(Double(dominant.index) * 45, words: words), dominant.percent))
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
        }
    }

    @ViewBuilder
    private var forecastDirectionCard: some View {
        let words = windDirection == "words"
        let bearings = hours.compactMap(\.bearing)
        let bearing = bearings.first
        let shares = Self.forecastShares(bearings)
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Label(L10n.tr("Forecast direction"), systemImage: "safari")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
                if let bearing {
                    HStack(alignment: .center, spacing: 16) {
                        WindRose(shares: shares, current: bearing, size: 150)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L10n.tr("Forecast: from the %@", Compass.label(bearing, words: words)))
                                .font(.title3.weight(.semibold))
                            Text(L10n.tr("Blowing towards the %@", Compass.label(bearing + 180, words: words)))
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.8))
                            Text(L10n.tr("Held at the current direction for the next 24 hours."))
                                .font(.footnote)
                                .foregroundStyle(.white.opacity(0.7))
                        }
                        Spacer(minLength: 0)
                    }
                } else {
                    Text(L10n.tr("No wind direction yet"))
                        .font(.title3.weight(.semibold))
                }
            }
            .foregroundStyle(.white)
        }
    }

    private static func forecastShares(_ bearings: [Double]) -> [Double] {
        var counts = Array(repeating: 0.0, count: 8)
        for b in bearings { counts[WindRoseData.index(b)] += 1 }
        let top = counts.max() ?? 0
        return top > 0 ? counts.map { $0 / top } : counts
    }

    @ViewBuilder
    private func recordsCard(_ r: StationRecords) -> some View {
        let entries = RecordEntries.forKind(r, kind: kind, units: units)
        if !entries.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Label(L10n.tr("Records"), systemImage: "trophy")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.7))
                        Spacer()
                        Text(range.label)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    RecordGrid(entries: entries)
                }
            }
        }
    }

    private func insightCard(_ i: Insight) -> some View {
        Card {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(i.status).font(.title2.weight(.semibold))
                    Text(i.detail).font(.subheadline).foregroundStyle(.white.opacity(0.85))
                }
                Spacer()
                Button { showInfo = true } label: {
                    Image(systemName: "info.circle").font(.title2)
                }
                .buttonStyle(.plain)
            }
            .foregroundStyle(.white)
        }
    }

    @ViewBuilder
    private func sections(_ h: History) -> some View {
        switch kind {
        case .temperature:
            MetricChart(title: "Outdoor temperature", unit: units.temp.rawValue, color: .orange,
                        points: ChartPoint.from(h, "temp_out_f", band: true) { f in
                            units.temp == .fahrenheit ? f : (f - 32) * 5 / 9
                        }, decimals: 1)
            forecastChart("Forecast temperature", unit: units.temp.rawValue, color: .orange, decimals: 0,
                          points: hours.map { ($0.target_ts, units.tempDisplay(celsius: $0.temp)) })

        case .wind:
            windCard(h)
            MetricChart(title: "Wind speed", unit: units.wind.rawValue, color: .blue,
                        points: ChartPoint.from(h, "wind_mph", band: true) { units.wind.convert($0) }, decimals: 1)
            MetricChart(title: "Gusts", unit: units.wind.rawValue, color: .cyan,
                        points: ChartPoint.from(h, "gust_mph", band: false) { units.wind.convert($0) }, decimals: 1)
            forecastChart("Forecast wind", unit: units.wind.rawValue, color: .blue, decimals: 1,
                          points: hours.compactMap { h in h.wind.map { (h.target_ts, units.wind.convert($0 * 2.23694)) } })
            forecastDirectionCard

        case .pressure:
            MetricChart(title: L10n.tr(units.pressureReference == .station ? "Station pressure" : "Sea-level pressure"),
                        unit: units.pressure.rawValue, color: .purple,
                        points: ChartPoint.from(h, "pressure_inhg", band: false) { units.pressureValueFromSeaLevel($0) },
                        decimals: units.pressure.digits)
            forecastChart("Forecast pressure", unit: units.pressure.rawValue, color: .purple, decimals: units.pressure.digits,
                          points: hours.compactMap { h in h.pressure.map { (h.target_ts, units.pressureValueFromSeaLevelHPa($0)) } })

        case .humidity:
            MetricChart(title: "Humidity", unit: "%", color: .teal,
                        points: ChartPoint.from(h, "hum_out", band: true) { $0 }, decimals: 0)
            forecastChart("Forecast humidity", unit: "%", color: .teal, decimals: 0,
                          points: hours.compactMap { h in h.humidity.map { (h.target_ts, $0) } })

        case .rain:
            MetricChart(title: "Rain today", unit: units.rain.rawValue, color: .indigo,
                        points: ChartPoint.from(h, "rain_daily", band: false) { units.rain.convert($0) },
                        decimals: units.rain.digits)
            MetricChart(title: "Rain rate", unit: units.rain.rawValue + "/h", color: .indigo,
                        points: ChartPoint.from(h, "rain_rate", band: false) { units.rain.convert($0) },
                        decimals: units.rain.digits + 1)
            forecastChart("Chance of rain", unit: "%", color: .cyan, decimals: 0,
                          points: hours.map { ($0.target_ts, Double($0.precip_prob)) })

        case .uv:
            MetricChart(title: "UV index", unit: "UV", color: .yellow,
                        points: ChartPoint.from(h, "uvi", band: false) { $0 }, decimals: 1)
            MetricChart(title: "Solar radiation", unit: "W/m²", color: .orange,
                        points: ChartPoint.from(h, "solar_wm2", band: true) { $0 }, decimals: 0)

        case .indoor:
            MetricChart(title: "Indoor temperature", unit: units.temp.rawValue, color: .orange,
                        points: ChartPoint.from(h, "temp_in_f", band: false) { f in
                            units.temp == .fahrenheit ? f : (f - 32) * 5 / 9
                        }, decimals: 1)
            MetricChart(title: "Indoor humidity", unit: "%", color: .teal,
                        points: ChartPoint.from(h, "hum_in", band: false) { $0 }, decimals: 0)
        }
    }

    @ViewBuilder
    private func forecastChart(_ title: String, unit: String, color: Color, decimals: Int, points: [(Int, Double)], direction: Bool = false) -> some View {
        if !points.isEmpty {
            MetricChart(
                title: title,
                unit: unit,
                color: color,
                points: points.map { ChartPoint(date: Date(timeIntervalSince1970: TimeInterval($0.0)), value: $0.1, low: nil, high: nil) },
                decimals: decimals,
                direction: direction
            )
        }
    }

    private func hour24(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = AppLanguage.saved.locale
        f.dateFormat = "HH"
        return f.string(from: date)
    }

    private func load() async {
        let config = ServerConfig.load()
        let requested = range
        let client = APIClient(baseURL: config.baseURL, token: config.token)
        do {
            let value = try await client.history(requested)
            if range == requested {
                history = value
                loadError = nil
            }
            if let rec = try? await client.records(requested), range == requested {
                records = rec
            }
        } catch APIError.cancelled {
        } catch {
            if range == requested && history == nil {
                loadError = L10n.tr("Can't reach the server. Pull down to try again.")
            }
        }
    }
}

struct InsightSheet: View {
    let title: String
    let insight: Insight
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(insight.what)
                        .font(.body)
                        .foregroundStyle(.white.opacity(0.9))
                    Text(L10n.tr("What the readings mean"))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .textCase(.uppercase)
                    ForEach(insight.guide) { row in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.range).font(.subheadline.weight(.semibold))
                            Text(row.meaning).font(.subheadline).foregroundStyle(.white.opacity(0.8))
                        }
                    }
                }
                .foregroundStyle(.white)
                .padding()
            }
            .background(WeatherBackground(condition: "cloudy").ignoresSafeArea())
            .navigationTitle(L10n.tr("About %@", title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("Done")) { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
