import SwiftUI

struct HistoryView: View {
    @ObservedObject var store: WeatherStore
    @AppStorage(UnitKey.temp) private var tempUnit = TempUnit.fahrenheit.rawValue
    @AppStorage(UnitKey.pressure) private var pressureUnit = PressureUnit.inHg.rawValue
    @AppStorage(UnitKey.pressureReference) private var pressureReference = PressureReference.station.rawValue
    @AppStorage(UnitKey.wind) private var windUnit = WindUnit.mph.rawValue
    @AppStorage(UnitKey.rain) private var rainUnit = RainUnit.inches.rawValue

    @State private var daily: [DailyDay] = []

    private var units: Units {
        Units(temp: tempUnit, pressure: pressureUnit, wind: windUnit, rain: rainUnit)
    }

    private var temp: TempUnit { TempUnit(rawValue: tempUnit) ?? .fahrenheit }
    private var pressure: PressureUnit { PressureUnit(rawValue: pressureUnit) ?? .inHg }
    private var wind: WindUnit { WindUnit(rawValue: windUnit) ?? .mph }
    private var rain: RainUnit { RainUnit(rawValue: rainUnit) ?? .inches }

    var body: some View {
        NavigationStack {
            WeatherPage(title: "History", condition: store.skyCondition, isRoot: true, onRefresh: {
                await store.loadHistory()
                await loadDaily()
            }) {
                Picker("Range", selection: Binding(
                    get: { store.range },
                    set: { r in Task { await store.setRange(r) } }
                )) {
                    ForEach(HistoryRange.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)

                Text("Your station's history began on 28 Dec 2026. Longer ranges fill in as the logger keeps running.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, alignment: .leading)

                dailyCard
                if let h = store.history, !h.points.isEmpty {
                    MetricChart(title: "Temperature", unit: temp.rawValue, color: .orange,
                                points: points(h, "temp_out_f", band: true) { f in
                                    temp == .fahrenheit ? f : (f - 32) * 5 / 9
                                }, decimals: 1)
                    MetricChart(title: "Humidity", unit: "%", color: .teal,
                                points: points(h, "hum_out", band: true) { $0 }, decimals: 0)
                    MetricChart(title: L10n.tr(units.pressureReference == .station ? "Station pressure" : "Sea-level pressure"),
                                unit: pressure.rawValue, color: .purple,
                                points: points(h, "pressure_inhg", band: false) { units.pressureValueFromSeaLevel($0) },
                                decimals: pressure.digits)
                    MetricChart(title: "Wind", unit: wind.rawValue, color: .blue,
                                points: points(h, "wind_mph", band: true) { wind.convert($0) }, decimals: 1)
                    MetricChart(title: "Rain", unit: rain.rawValue, color: .indigo,
                                points: points(h, "rain_daily", band: false) { rain.convert($0) },
                                decimals: rain.digits)
                    MetricChart(title: "Solar", unit: "W/m²", color: .yellow,
                                points: points(h, "solar_wm2", band: false) { $0 }, decimals: 0)
                } else {
                    Card {
                        Text("No history yet for this range.")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.8))
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .task { await loadDaily() }
        }
    }

    private var dailyCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Label("Daily summary", systemImage: "calendar")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
                if daily.isEmpty {
                    Text("Daily totals appear as the station logs each day.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                } else {
                    recordsRow
                    Divider().overlay(Color.white.opacity(0.2))
                    ForEach(daily) { d in
                        HStack(alignment: .firstTextBaseline) {
                            Text(dayLabel(d.date) + (d.complete ? "" : " *"))
                                .font(.subheadline.weight(.semibold))
                                .frame(width: 96, alignment: .leading)
                            Text(d.high_c.map { units.tempC($0) } ?? "—") + Text(" / ").foregroundColor(.white.opacity(0.6)) + Text(d.low_c.map { units.tempC($0) } ?? "—")
                            Spacer()
                            Text(units.rainInches(d.rain_in)).font(.subheadline).foregroundStyle(.white.opacity(0.8))
                        }
                        .font(.subheadline)
                    }
                    Text("* day still in progress. Year-on-year comparisons appear after a year of readings.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            .foregroundStyle(.white)
        }
    }

    private var recordsRow: some View {
        let highs = daily.compactMap(\.high_c)
        let lows = daily.compactMap(\.low_c)
        let gusts = daily.compactMap(\.gust_mph)
        let rains = daily.compactMap(\.rain_in)
        return HStack(alignment: .top, spacing: 14) {
            recordCell("Highest", highs.max().map { units.tempC($0) } ?? "—")
            recordCell("Lowest", lows.min().map { units.tempC($0) } ?? "—")
            recordCell("Strongest gust", gusts.max().map { units.windMph($0) } ?? "—")
            recordCell("Most rain", rains.max().map { units.rainInches($0) } ?? "—")
        }
    }

    private func recordCell(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.white.opacity(0.7))
            Text(value).font(.subheadline.weight(.semibold)).minimumScaleFactor(0.7).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func dayLabel(_ iso: String) -> String {
        let input = DateFormatter()
        input.dateFormat = "yyyy-MM-dd"
        input.timeZone = .current
        guard let date = input.date(from: iso) else { return iso }
        let output = DateFormatter()
        output.dateFormat = "EEE d MMM"
        return output.string(from: date)
    }

    private func loadDaily() async {
        let config = ServerConfig.load()
        let client = APIClient(baseURL: config.baseURL, token: config.token)
        if let list = try? await client.daily(days: 30) {
            daily = list.days
        }
    }

    private func points(_ h: History, _ metric: String, band: Bool, convert: (Double) -> Double) -> [ChartPoint] {
        h.points.compactMap { p in
            guard let stat = p.metrics[metric], let avg = stat.avg else { return nil }
            return ChartPoint(
                date: Date(timeIntervalSince1970: TimeInterval(p.t)),
                value: convert(avg),
                low: band ? stat.min.map(convert) : nil,
                high: band ? stat.max.map(convert) : nil
            )
        }
    }
}
