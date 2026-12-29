import SwiftUI
import WidgetKit

struct WeatherEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct WeatherProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeatherEntry {
        WeatherEntry(date: Date(), snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (WeatherEntry) -> Void) {
        completion(WeatherEntry(date: Date(), snapshot: context.isPreview ? .sample : WidgetSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WeatherEntry>) -> Void) {
        let now = Date()
        let snapshot = WidgetSnapshot.load()
        // Entries every 10 minutes, so the sky colour follows the sun between app refreshes.
        let entries = stride(from: 0, through: 30, by: 10).map {
            WeatherEntry(date: now.addingTimeInterval(Double($0) * 60), snapshot: snapshot)
        }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(30 * 60))))
    }
}

struct WeatherWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WeatherEntry

    var body: some View {
        switch family {
        case .accessoryInline, .accessoryCircular, .accessoryRectangular:
            lockScreen
        case .systemMedium:
            homeScreen(medium: true)
        default:
            homeScreen(medium: false)
        }
    }

    @ViewBuilder
    private var lockScreen: some View {
        if let s = entry.snapshot {
            switch family {
            case .accessoryInline:
                Text("\(s.temperature) · \(s.condition)")
            case .accessoryCircular:
                Gauge(value: min(max(s.temperatureC ?? 10, -10), 35), in: -10...35) {
                    Image(systemName: s.symbol)
                } currentValueLabel: {
                    Text(s.temperature).minimumScaleFactor(0.5).lineLimit(1)
                }
                .gaugeStyle(.accessoryCircularCapacity)
            default:
                VStack(alignment: .leading, spacing: 2) {
                    Label("\(s.temperature) · \(s.condition)", systemImage: s.symbol)
                        .font(.headline).lineLimit(1)
                    Text(s.rain).font(.caption).lineLimit(1)
                    Text(s.station).font(.caption2).lineLimit(1)
                }
            }
        } else {
            Text("Open Weather once")
        }
    }

    private func homeScreen(medium: Bool) -> some View {
        let snapshot = entry.snapshot
        let phase = DayPhase.at(entry.date,
                                latitude: snapshot?.latitude ?? 51.5,
                                longitude: snapshot?.longitude ?? -0.1)
        let colors = widgetColors(phase: phase, condition: snapshot?.conditionKey ?? "partlycloudy")
        return Group {
            if let s = snapshot {
                if medium {
                    mediumContent(s)
                } else {
                    smallContent(s)
                }
            } else {
                emptyContent
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
    }

    /// The app's night sky is almost black, which reads as a broken widget, so the widget uses a lighter navy.
    private func widgetColors(phase: DayPhase, condition: String) -> [Color] {
        if phase == .night {
            return [Color(red: 0.12, green: 0.19, blue: 0.38), Color(red: 0.22, green: 0.32, blue: 0.56)]
        }
        return SkyPalette.colors(phase: phase, condition: condition)
    }

    /// Minutes since the app last wrote the snapshot, or nil if it is fresh.
    private func staleMinutes(_ s: WidgetSnapshot) -> Int? {
        let age = entry.date.timeIntervalSince1970 - s.updated
        return age > 30 * 60 ? Int(age / 60) : nil
    }

    private func stationLine(_ s: WidgetSnapshot) -> (text: String, level: String?) {
        if let minutes = staleMinutes(s) {
            return ("Updated \(minutes) min ago", "stale")
        }
        return (s.station, s.stationLevel)
    }

    private func smallContent(_ s: WidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Image(systemName: s.symbol).font(.title2).symbolRenderingMode(.multicolor)
                Spacer()
                StatusDot(level: s.stationLevel)
            }
            Spacer(minLength: 4)
            Text(s.temperature)
                .font(.system(size: 44, weight: .light, design: .rounded))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(s.condition).font(.subheadline.weight(.semibold)).lineLimit(1)
            if !s.highLow.isEmpty {
                Text(s.highLow).font(.caption).opacity(0.85).lineLimit(1)
            }
        }
    }

    private func mediumContent(_ s: WidgetSnapshot) -> some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: s.symbol).symbolRenderingMode(.multicolor)
                    Text(s.condition).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(s.temperature)
                    .font(.system(size: 46, weight: .light, design: .rounded))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(s.feelsLike).font(.caption).opacity(0.85).lineLimit(1)
                if !s.highLow.isEmpty {
                    Text(s.highLow).font(.caption).opacity(0.85).lineLimit(1)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                if let trend = s.trend, trend.count > 1 {
                    Text("Next 12 hours").font(.caption2).opacity(0.75)
                    Sparkline(values: trend).frame(height: 40)
                }
                Spacer(minLength: 0)
                Label(s.rain, systemImage: "drop.fill")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                let line = stationLine(s)
                HStack(spacing: 6) {
                    StatusDot(level: line.level)
                    Text(line.text).font(.caption2).opacity(0.85).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var emptyContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "cloud.sun.fill").font(.title2).symbolRenderingMode(.multicolor)
            Spacer(minLength: 0)
            Text("Open Weather once to show readings here.")
                .font(.caption)
                .multilineTextAlignment(.leading)
        }
    }
}

struct StatusDot: View {
    let level: String?

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
    }

    private var color: Color {
        switch level {
        case "warn": return .orange
        case "offline": return .red
        case "stale": return .gray
        default: return .green
        }
    }
}

struct Sparkline: View {
    let values: [Double]

    var body: some View {
        GeometryReader { geo in
            let points = Sparkline.points(values, in: geo.size)
            if let first = points.first, let last = points.last {
                Path { p in
                    p.move(to: CGPoint(x: first.x, y: geo.size.height))
                    p.addLine(to: first)
                    points.dropFirst().forEach { p.addLine(to: $0) }
                    p.addLine(to: CGPoint(x: last.x, y: geo.size.height))
                    p.closeSubpath()
                }
                .fill(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0)], startPoint: .top, endPoint: .bottom))

                Path { p in
                    p.move(to: first)
                    points.dropFirst().forEach { p.addLine(to: $0) }
                }
                .stroke(.white, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
    }

    private static func points(_ values: [Double], in size: CGSize) -> [CGPoint] {
        guard let lo = values.min(), let hi = values.max(), values.count > 1 else { return [] }
        let span = max(hi - lo, 1)
        return values.enumerated().map { index, value in
            CGPoint(x: size.width * CGFloat(index) / CGFloat(values.count - 1),
                    y: size.height * (1 - CGFloat((value - lo) / span)))
        }
    }
}

extension WidgetSnapshot {
    static let sample = WidgetSnapshot(
        updated: 0,
        temperature: "14°",
        temperatureC: 14,
        feelsLike: "Feels like 13°",
        condition: "Partly cloudy",
        conditionKey: "partlycloudy",
        symbol: "cloud.sun.fill",
        highLow: "H 16° · L 9°",
        rain: "No rain likely in 24 h",
        station: "Station live",
        stationLevel: "ok",
        trend: [9, 10, 11, 12, 13, 14, 14, 15, 15, 14, 13, 12],
        latitude: 51.5,
        longitude: -0.1
    )
}

struct WeatherWidget: Widget {
    let kind = "WeatherWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WeatherProvider()) { entry in
            WeatherWidgetView(entry: entry)
        }
        .configurationDisplayName("Weather at home")
        .description("Temperature, condition, the next 12 hours, rain timing and station status.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

@main
struct WeatherWidgetBundle: WidgetBundle {
    var body: some Widget {
        WeatherWidget()
    }
}
