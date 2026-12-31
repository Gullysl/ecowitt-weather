import Charts
import SwiftUI

struct StationView: View {
    var condition: String = "cloudy"
    @State private var stats: StationStats?
    @State private var history: History?
    @State private var range: HistoryRange = .day
    @State private var error: String?

    var body: some View {
        WeatherPage(title: "Station", condition: condition, onRefresh: { await load() }) {
            if let error {
                HStack(spacing: 8) {
                    Image(systemName: "wifi.exclamationmark")
                    Text(error)
                }
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
            }

            Picker(L10n.tr("Range"), selection: $range) {
                ForEach(HistoryRange.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)

            if let s = stats {
                healthCard(s)
                batterySection(s)
                arraySection(s)
                solarSection(s)
                aboutCard(s)
            } else {
                ProgressView().tint(.white).padding(.top, 40)
            }
        }
        .task(id: range) { await load() }
    }

    // MARK: - Health overview

    private func healthCard(_ s: StationStats) -> some View {
        let console = Self.console(s.battery_console)
        let array = Self.array(s.battery_array)
        let coverage = Self.coverage(s).map { "\($0)% logged, 24 h" } ?? "—"
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                Label(L10n.tr("Station health"), systemImage: "heart.text.square.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
                HStack(alignment: .top, spacing: 12) {
                    healthCell(console.icon, "Console", console.short)
                    healthCell(array.icon, "Outdoor array", array.short)
                    healthCell("externaldrive.connected.to.line.below", "Data", coverage)
                }
            }
        }
    }

    private func healthCell(_ icon: String, _ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.white)
            Text(L10n.tr(title))
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Console battery

    private func batterySection(_ s: StationStats) -> some View {
        let info = Self.console(s.battery_console)
        return VStack(spacing: 14) {
            Card {
                VStack(alignment: .leading, spacing: 6) {
                    Label(L10n.tr("Console battery"), systemImage: info.icon)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                    Text(info.voltage)
                        .font(.system(size: 44, weight: .light))
                        .foregroundStyle(.white)
                    Text(info.detail)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                    if let lo = s.battery_min_24h, let hi = s.battery_max_24h, lo != hi {
                        Text(String(format: "Last 24 hours: %.2f–%.2f V", lo, hi))
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            MetricChart(title: "Console battery voltage", unit: "V", color: .green, points: points("battery_console", band: true), decimals: 2)
        }
    }

    // MARK: - Outdoor array

    private func arraySection(_ s: StationStats) -> some View {
        let info = Self.array(s.battery_array)
        let low = history.map(Self.arrayLowSummary) ?? "Battery flag history will appear as readings build up."
        return Card {
            VStack(alignment: .leading, spacing: 6) {
                Label(L10n.tr("Outdoor sensor array"), systemImage: info.icon)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Text(info.long)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                Text(low)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.85))
                Text(L10n.tr("Battery status reported by the outdoor array (rain, wind and temperature sensors)."))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Solar

    private func solarSection(_ s: StationStats) -> some View {
        let summary = history.map(Self.solarSummary)
        let peak = summary?.peak ?? s.solar_peak_24h
        let avg = summary?.avgLit ?? s.solar_avg_24h
        return VStack(spacing: 14) {
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    Label(L10n.tr("Solar panel"), systemImage: "sun.max.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(s.solar_now.map { String(format: "%.0f", $0) } ?? "—")
                            .font(.system(size: 44, weight: .light))
                        Text("W/m²").font(.title3).foregroundStyle(.white.opacity(0.7))
                    }
                    .foregroundStyle(.white)
                    HStack(spacing: 20) {
                        stat("Peak", peak.map { String(format: "%.0f W/m²", $0) } ?? "—")
                        stat("Average when lit", avg.map { String(format: "%.0f W/m²", $0) } ?? "—")
                        stat("UV", s.uvi_now.map { String(format: "%.0f", $0) } ?? "—")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            MetricChart(title: "Solar radiation", unit: "W/m²", color: .orange, points: points("solar_wm2", band: true), decimals: 0)
            MetricChart(title: "UV index", unit: "UV", color: .yellow, points: points("uvi", band: false), decimals: 1)
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(L10n.tr(title)).font(.caption).foregroundStyle(.white.opacity(0.7))
            Text(value).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
        }
    }

    // MARK: - About

    private func aboutCard(_ s: StationStats) -> some View {
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.saved.locale
        formatter.dateFormat = "d MMM HH:mm"
        let since = s.first_ts.map { formatter.string(from: Date(timeIntervalSince1970: TimeInterval($0))) } ?? "—"
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                Label(L10n.tr("About this station"), systemImage: "info.circle")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Text(since + " · " + s.readings.formatted() + " readings logged. Logged by the Pi every minute, sent every 5 minutes.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.9))
                Text(L10n.tr("Battery: good is above 4.3 V. Below 4.0 V, change or charge the console's backup battery. The outdoor array reports a simple OK or low flag. Rain, wind and temperature sensors share its batteries, and its small solar panel keeps it topped up.\n\nSolar: a clear summer noon can reach about 1000 W/m². A grey winter day is often under 50 W/m². The solar panel also charges the outdoor array's batteries, so higher readings mean better charging.\n\nGraphs: stored on the Pi at one reading a minute and grouped for longer ranges (5 minutes for 1D, 30 minutes for 1W, 2 hours for 1M, 12 hours for 1Y, daily for All). The shaded band shows the lowest to highest reading in each group. Data coverage compares the groups logged with the groups expected since the first one in this range.\n\nOnly the console voltage and array flag are available through Ecowitt's cloud API. Individual sensor battery levels are not reported."))
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
            }
            .foregroundStyle(.white)
        }
    }

    // MARK: - Helpers

    private func points(_ metric: String, band: Bool) -> [ChartPoint] {
        guard let h = history else { return [] }
        return ChartPoint.from(h, metric, band: band) { $0 }
    }

    private static func console(_ v: Double?) -> (voltage: String, short: String, detail: String, icon: String) {
        guard let v else {
            return ("—", "No reading", "No reading", "battery.0")
        }
        let status: String
        let icon: String
        if v >= 4.3 {
            status = "Good"
            icon = "battery.100"
        } else if v >= 4.0 {
            status = "Getting low"
            icon = "battery.50"
        } else {
            status = "Low"
            icon = "battery.25"
        }
        return (
            String(format: "%.2f V", v),
            status,
            status + " · the WS3900A console's backup battery or mains supply",
            icon
        )
    }

    private static func array(_ v: Double?) -> (short: String, long: String, icon: String) {
        guard let v else {
            return ("No reading", "No reading yet", "battery.0")
        }
        if v == 0 {
            return ("OK", "OK", "battery.100")
        }
        return ("Low", "Low, replace the batteries", "battery.25")
    }

    /// Share of expected one-minute readings actually logged over the last 24 hours (or since the logger started).
    private static func coverage(_ s: StationStats) -> Int? {
        guard let now = s.ts, let first = s.first_ts, now > first else { return nil }
        let expected = Double(min(86400, now - first)) / 60
        guard expected >= 10 else { return nil }
        let logged = Double(s.readings_24h ?? 0)
        return min(100, Int((logged / expected * 100).rounded()))
    }

    private static func arrayLowSummary(_ h: History) -> String {
        let samples = h.points.compactMap { p -> (Int, Double)? in
            guard let stat = p.metrics["battery_array"], let high = stat.max else { return nil }
            return (p.t, high)
        }
        guard !samples.isEmpty else {
            return "No battery flag history for this range yet."
        }
        let low = samples.filter { $0.1 > 0 }
        if low.isEmpty {
            return "No low-battery reports in this period."
        }
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.saved.locale
        formatter.dateFormat = "d MMM HH:mm"
        let last = formatter.string(from: Date(timeIntervalSince1970: TimeInterval(low.last?.0 ?? 0)))
        return "Low battery reported in \(low.count) of \(samples.count) intervals. Last at \(last)."
    }

    private static func solarSummary(_ h: History) -> (peak: Double?, avgLit: Double?) {
        var peak: Double?
        var sum = 0.0
        var lit = 0
        for p in h.points {
            guard let stat = p.metrics["solar_wm2"] else { continue }
            if let high = stat.max {
                peak = max(peak ?? high, high)
            }
            if let avg = stat.avg, avg > 0 {
                sum += avg
                lit += 1
            }
        }
        return (peak, lit > 0 ? sum / Double(lit) : nil)
    }

    private func load() async {
        let config = ServerConfig.load()
        let client = APIClient(baseURL: config.baseURL, token: config.token)
        let requestedRange = range

        do {
            let value = try await withRetry { try await client.stationStats() }
            stats = value
            error = nil
        } catch APIError.cancelled {
            return
        } catch {
            if stats == nil {
                self.error = L10n.tr("Can't reach the server. Pull down to try again.")
            }
            return
        }

        do {
            let value = try await withRetry { try await client.history(requestedRange) }
            if range == requestedRange {
                history = value
                error = nil
            }
        } catch APIError.cancelled {
        } catch {
            if history == nil {
                self.error = L10n.tr("Can't load history. Pull down to try again.")
            }
        }
    }

    private func withRetry<T>(_ operation: () async throws -> T) async throws -> T {
        do {
            return try await operation()
        } catch APIError.cancelled {
            throw APIError.cancelled
        } catch {
            if Task.isCancelled { throw APIError.cancelled }
            try? await Task.sleep(nanoseconds: 600_000_000)
            if Task.isCancelled { throw APIError.cancelled }
            return try await operation()
        }
    }
}
