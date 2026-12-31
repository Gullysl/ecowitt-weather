import SwiftUI

struct RecordEntry: Identifiable {
    let id: String
    let title: String
    let value: String
    let date: String?
    let icon: String
}

/// Two-column grid of station records: title, value and when it happened.
struct RecordGrid: View {
    let entries: [RecordEntry]

    private let columns = [
        GridItem(.flexible(minimum: 0), spacing: 12, alignment: .leading),
        GridItem(.flexible(minimum: 0), spacing: 12, alignment: .leading),
    ]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
            ForEach(entries) { entry in
                VStack(alignment: .leading, spacing: 2) {
                    Label {
                        Text(entry.title).lineLimit(1).minimumScaleFactor(0.75)
                    } icon: {
                        Image(systemName: entry.icon).font(.caption2)
                    }
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
                    Text(entry.value)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if let date = entry.date {
                        Text(date)
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.6))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(.white)
    }
}

/// Turns the server's raw record values into display-ready entries.
enum RecordEntries {
    enum Side { case high, low }

    static func all(_ r: StationRecords, units: Units) -> [RecordEntry] {
        var out: [RecordEntry] = []
        append(&out, r, "temp_out_f", .high, L10n.tr("Hottest"), "thermometer") { units.tempF($0) }
        append(&out, r, "temp_out_f", .low, L10n.tr("Coldest"), "thermometer.snowflake") { units.tempF($0) }
        append(&out, r, "hum_out", .high, L10n.tr("Highest humidity"), "humidity.fill") { percent($0) }
        append(&out, r, "hum_out", .low, L10n.tr("Lowest humidity"), "humidity") { percent($0) }
        append(&out, r, "pressure_inhg", .high, L10n.tr("Highest pressure"), "gauge.medium") { units.pressureInHg($0) }
        append(&out, r, "pressure_inhg", .low, L10n.tr("Lowest pressure"), "gauge.medium") { units.pressureInHg($0) }
        append(&out, r, "wind_mph", .high, L10n.tr("Strongest wind"), "wind") { units.windMph($0, digits: 1) }
        append(&out, r, "gust_mph", .high, L10n.tr("Strongest gust"), "wind") { units.windMph($0, digits: 1) }
        append(&out, r, "rain_daily", .high, L10n.tr("Most rain in a day"), "cloud.rain.fill") { units.rainInches($0) }
        append(&out, r, "rain_rate", .high, L10n.tr("Heaviest rain rate"), "cloud.heavyrain.fill") { units.rainInches($0, perHour: true) }
        append(&out, r, "uvi", .high, L10n.tr("Highest UV"), "sun.max.fill") { String(format: "%.1f", $0) }
        append(&out, r, "solar_wm2", .high, L10n.tr("Peak solar"), "sun.max") { String(format: "%.0f W/m²", $0) }
        append(&out, r, "temp_in_f", .high, L10n.tr("Warmest indoors"), "house.fill") { units.tempF($0) }
        append(&out, r, "temp_in_f", .low, L10n.tr("Coolest indoors"), "house") { units.tempF($0) }
        append(&out, r, "hum_in", .high, L10n.tr("Most humid inside"), "drop.fill") { percent($0) }
        append(&out, r, "hum_in", .low, L10n.tr("Driest inside"), "drop") { percent($0) }
        return out
    }

    static func forKind(_ r: StationRecords, kind: DetailKind, units: Units) -> [RecordEntry] {
        var out: [RecordEntry] = []
        switch kind {
        case .temperature:
            append(&out, r, "temp_out_f", .high, L10n.tr("Hottest"), "thermometer") { units.tempF($0) }
            append(&out, r, "temp_out_f", .low, L10n.tr("Coldest"), "thermometer.snowflake") { units.tempF($0) }
        case .wind:
            append(&out, r, "wind_mph", .high, L10n.tr("Strongest wind"), "wind") { units.windMph($0, digits: 1) }
            append(&out, r, "gust_mph", .high, L10n.tr("Strongest gust"), "wind") { units.windMph($0, digits: 1) }
        case .pressure:
            append(&out, r, "pressure_inhg", .high, L10n.tr("Highest pressure"), "gauge.medium") { units.pressureInHg($0) }
            append(&out, r, "pressure_inhg", .low, L10n.tr("Lowest pressure"), "gauge.medium") { units.pressureInHg($0) }
        case .humidity:
            append(&out, r, "hum_out", .high, L10n.tr("Highest humidity"), "humidity.fill") { percent($0) }
            append(&out, r, "hum_out", .low, L10n.tr("Lowest humidity"), "humidity") { percent($0) }
        case .rain:
            append(&out, r, "rain_daily", .high, L10n.tr("Most rain in a day"), "cloud.rain.fill") { units.rainInches($0) }
            append(&out, r, "rain_rate", .high, L10n.tr("Heaviest rain rate"), "cloud.heavyrain.fill") { units.rainInches($0, perHour: true) }
        case .uv:
            append(&out, r, "uvi", .high, L10n.tr("Highest UV"), "sun.max.fill") { String(format: "%.1f", $0) }
            append(&out, r, "solar_wm2", .high, L10n.tr("Peak solar"), "sun.max") { String(format: "%.0f W/m²", $0) }
        case .indoor:
            append(&out, r, "temp_in_f", .high, L10n.tr("Warmest indoors"), "house.fill") { units.tempF($0) }
            append(&out, r, "temp_in_f", .low, L10n.tr("Coolest indoors"), "house") { units.tempF($0) }
            append(&out, r, "hum_in", .high, L10n.tr("Most humid inside"), "drop.fill") { percent($0) }
            append(&out, r, "hum_in", .low, L10n.tr("Driest inside"), "drop") { percent($0) }
        }
        return out
    }

    static func date(_ ts: Int) -> String {
        let f = DateFormatter()
        f.locale = AppLanguage.saved.locale
        f.locale = AppLanguage.saved.locale
        f.setLocalizedDateFormatFromTemplate("d MMM yyyy jj:mm")
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }

    static func day(_ ts: Int) -> String {
        let f = DateFormatter()
        f.locale = AppLanguage.saved.locale
        f.locale = AppLanguage.saved.locale
        f.setLocalizedDateFormatFromTemplate("d MMM yyyy")
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }

    private static func percent(_ value: Double) -> String {
        String(format: "%.0f%%", value)
    }

    private static func append(_ out: inout [RecordEntry], _ r: StationRecords, _ key: String,
                               _ side: Side, _ title: String, _ icon: String,
                               value: (Double) -> String) {
        guard let record = r.records[key] else { return }
        let extreme = side == .high ? record.high : record.low
        guard let extreme else { return }
        out.append(RecordEntry(
            id: key + (side == .high ? "-high" : "-low"),
            title: title,
            value: value(extreme.value),
            date: date(extreme.ts),
            icon: icon
        ))
    }
}
