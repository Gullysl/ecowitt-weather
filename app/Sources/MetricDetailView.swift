import SwiftUI

enum DetailKind: String, Identifiable {
    case temperature, wind, pressure, humidity, rain, uv, indoor

    var id: String { rawValue }

    var title: String {
        switch self {
        case .temperature: return "Temperature"
        case .wind: return "Wind"
        case .pressure: return "Pressure"
        case .humidity: return "Humidity"
        case .rain: return "Rain"
        case .uv: return "UV & Solar"
        case .indoor: return "Indoor"
        }
    }
}

struct MetricDetailView: View {
    let kind: DetailKind
    @ObservedObject var store: WeatherStore
    @AppStorage(UnitKey.temp) private var tempUnit = TempUnit.fahrenheit.rawValue
    @AppStorage(UnitKey.pressure) private var pressureUnit = PressureUnit.inHg.rawValue
    @AppStorage(UnitKey.wind) private var windUnit = WindUnit.mph.rawValue
    @AppStorage(UnitKey.rain) private var rainUnit = RainUnit.inches.rawValue

    @AppStorage(DisplayKey.windDirection) private var windDirection = "words"
    @State private var range: HistoryRange = .day
    @State private var history: History?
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
            insightCard(insight)

            Picker("Range", selection: $range) {
                ForEach(HistoryRange.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)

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
                        Text("From the \(Compass.label(now, words: words))")
                            .font(.title3.weight(.semibold))
                        Text("Blowing towards the \(Compass.label(now + 180, words: words))")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.8))
                    } else {
                        Text("No wind direction yet").font(.title3.weight(.semibold))
                    }
                    if let dominant {
                        Text("Mostly from the \(Compass.label(Double(dominant.index) * 45, words: words)) (\(dominant.percent)% of this period)")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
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
            forecastChart("Forecast direction", unit: "°", color: .mint, decimals: 0,
                          points: hours.compactMap { h in h.bearing.map { (h.target_ts, $0) } })

        case .pressure:
            MetricChart(title: "Sea-level pressure", unit: units.pressure.rawValue, color: .purple,
                        points: ChartPoint.from(h, "pressure_inhg", band: false) { units.pressure.convert($0) },
                        decimals: units.pressure.digits)
            forecastChart("Forecast pressure", unit: units.pressure.rawValue, color: .purple, decimals: units.pressure.digits,
                          points: hours.compactMap { h in h.pressure.map { (h.target_ts, units.pressure.convert($0 / 33.8639)) } })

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
    private func forecastChart(_ title: String, unit: String, color: Color, decimals: Int, points: [(Int, Double)]) -> some View {
        if !points.isEmpty {
            MetricChart(
                title: title,
                unit: unit,
                color: color,
                points: points.map { ChartPoint(date: Date(timeIntervalSince1970: TimeInterval($0.0)), value: $0.1, low: nil, high: nil) },
                decimals: decimals
            )
        }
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
        } catch APIError.cancelled {
        } catch {
            if range == requested && history == nil {
                loadError = "Can't reach the server. Pull down to try again."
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
                    Text("What the readings mean")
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
            .navigationTitle("About \(title)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
