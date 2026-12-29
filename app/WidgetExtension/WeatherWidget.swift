import SwiftUI
import WidgetKit

struct WeatherEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct WeatherProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeatherEntry {
        WeatherEntry(date: Date(), snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (WeatherEntry) -> Void) {
        completion(WeatherEntry(date: Date(), snapshot: WidgetSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WeatherEntry>) -> Void) {
        let entry = WeatherEntry(date: Date(), snapshot: WidgetSnapshot.load())
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(20 * 60))))
    }
}

struct WeatherWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WeatherEntry

    var body: some View {
        if family == .accessoryInline || family == .accessoryCircular || family == .accessoryRectangular {
            lockScreen
        } else {
            homeScreen
        }
    }

    @ViewBuilder
    private var lockScreen: some View {
        if let s = entry.snapshot {
            switch family {
            case .accessoryInline:
                Text("\(s.temperature) · \(s.condition)")
            case .accessoryCircular:
                VStack(spacing: 0) {
                    Image(systemName: s.symbol).font(.caption)
                    Text(s.temperature).font(.system(size: 15, weight: .semibold)).minimumScaleFactor(0.5).lineLimit(1)
                }
            default:
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(s.temperature) · \(s.condition)").font(.headline).lineLimit(1)
                    Text(s.rain).font(.caption).lineLimit(1)
                    Text(s.station).font(.caption2).lineLimit(1)
                }
            }
        } else {
            Text("Open Weather once")
        }
    }

    @ViewBuilder
    private var homeScreen: some View {
        Group {
            if let s = entry.snapshot {
                if family == .systemSmall {
                    summary(s)
                } else {
                    HStack(alignment: .center, spacing: 16) {
                        summary(s)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(s.feelsLike).font(.caption)
                            Text(s.rain).font(.caption.weight(.semibold))
                            Text(s.station).font(.caption2).opacity(0.85)
                        }
                        Spacer(minLength: 0)
                    }
                }
            } else {
                Text("Open Weather once to show readings here.")
                    .font(.caption)
                    .multilineTextAlignment(.leading)
            }
        }
        .foregroundStyle(.white)
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Color(red: 0.16, green: 0.46, blue: 0.84), Color(red: 0.46, green: 0.72, blue: 0.95)],
                           startPoint: .top, endPoint: .bottom)
        )
    }

    private func summary(_ s: WidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Image(systemName: s.symbol)
                .font(.title3)
                .symbolRenderingMode(.multicolor)
            Spacer(minLength: 0)
            Text(s.temperature)
                .font(.system(size: 34, weight: .medium))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(s.condition).font(.caption.weight(.semibold))
            if !s.highLow.isEmpty {
                Text(s.highLow).font(.caption2).opacity(0.85)
            }
        }
    }
}

struct WeatherWidget: Widget {
    let kind = "WeatherWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WeatherProvider()) { entry in
            WeatherWidgetView(entry: entry)
        }
        .configurationDisplayName("Weather at home")
        .description("Temperature, condition, rain timing and station status.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

@main
struct WeatherWidgetBundle: WidgetBundle {
    var body: some Widget {
        WeatherWidget()
    }
}
