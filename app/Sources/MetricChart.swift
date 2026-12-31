import Charts
import SwiftUI

struct ChartPoint: Identifiable {
    let date: Date
    let value: Double
    let low: Double?
    let high: Double?

    var id: Date { date }

    static func from(_ h: History, _ metric: String, band: Bool, convert: (Double) -> Double) -> [ChartPoint] {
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

struct MetricChart: View {
    let title: String
    let unit: String
    let color: Color
    let points: [ChartPoint]
    let decimals: Int
    var bars: Bool = false
    var direction: Bool = false

    @State private var selectedDate: Date?
    @State private var expanded = false

    private var selected: ChartPoint? {
        guard let selectedDate else { return nil }
        return points.min(by: {
            abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate))
        })
    }

    private var hasBand: Bool { points.contains { $0.low != nil } }

    private var minimumPad: Double { chartMinimumPad(for: unit) }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(L10n.tr(title)).font(.headline)
                    if points.count > 1 {
                        Button { expanded = true } label: {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.6))
                                .padding(4)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    if let p = selected {
                        Text(direction ? Compass.label(p.value, words: false) : String(format: "%.\(decimals)f", p.value) + " " + unit)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(color)
                        Text(p.date, format: .dateTime.day().month(.abbreviated).hour().minute())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text(unit).font(.caption).foregroundStyle(.secondary)
                    }
                }
                if points.isEmpty {
                    Text(L10n.tr("No data for this range yet."))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(height: 180)
                } else {
                    InteractiveLineChart(
                        series: [ChartSeries(id: title, color: color, points: points)],
                        band: hasBand,
                        decimals: decimals,
                        minimumPad: minimumPad,
                        height: 180,
                        bars: bars,
                        direction: direction,
                        selectedDate: $selectedDate
                    )
                    if hasBand && !bars {
                        HStack(spacing: 16) {
                            HStack(spacing: 6) {
                                Capsule().fill(color).frame(width: 16, height: 3)
                                Text(L10n.tr("Average"))
                            }
                            HStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 2).fill(color.opacity(0.3)).frame(width: 16, height: 10)
                                Text(L10n.tr("Lowest to highest"))
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                    }
                }
            }
        }
        .sheet(isPresented: $expanded) {
            ExpandedChartSheet(
                title: title,
                unit: unit,
                color: color,
                points: points,
                decimals: decimals,
                hasBand: hasBand,
                minimumPad: minimumPad,
                bars: bars,
                direction: direction
            )
        }
        .onChange(of: points.first?.date) { _ in selectedDate = nil }
    }
}

private struct ExpandedChartSheet: View {
    let title: String
    let unit: String
    let color: Color
    let points: [ChartPoint]
    let decimals: Int
    let hasBand: Bool
    let minimumPad: Double
    let bars: Bool
    let direction: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var selectedDate: Date?

    private var selected: ChartPoint? {
        guard let selectedDate else { return nil }
        return points.min(by: {
            abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate))
        })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .firstTextBaseline) {
                        if let p = selected {
                            Text(direction ? Compass.label(p.value, words: false) : String(format: "%.\(decimals)f", p.value) + " " + unit)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(color)
                            Spacer()
                            Text(p.date, format: .dateTime.day().month(.abbreviated).hour().minute())
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        } else {
                            Text(unit).font(.subheadline).foregroundStyle(.secondary)
                            Spacer()
                        }
                    }
                    Card {
                        InteractiveLineChart(
                            series: [ChartSeries(id: title, color: color, points: points)],
                            band: hasBand,
                            decimals: decimals,
                            minimumPad: minimumPad,
                            height: 340,
                            bars: bars,
                            direction: direction,
                            selectedDate: $selectedDate
                        )
                    }
                    Text(L10n.tr("Pinch to zoom, drag to move around, and tap a point to inspect it."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if hasBand && !bars {
                        HStack(spacing: 16) {
                            HStack(spacing: 6) {
                                Capsule().fill(color).frame(width: 16, height: 3)
                                Text(L10n.tr("Average"))
                            }
                            HStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 2).fill(color.opacity(0.3)).frame(width: 16, height: 10)
                                Text(L10n.tr("Lowest to highest"))
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                    }
                }
                .padding()
            }
            .background(WeatherBackground(condition: "cloudy").ignoresSafeArea())
            .navigationTitle(L10n.tr(title))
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
