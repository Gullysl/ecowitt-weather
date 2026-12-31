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

    @State private var index: Int?

    private var selected: ChartPoint? {
        guard let index, points.indices.contains(index) else { return nil }
        return points[index]
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).font(.headline)
                    Spacer()
                    if let p = selected {
                        Text(String(format: "%.\(decimals)f", p.value) + " " + unit)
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
                    Text("No data for this range yet.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(height: 180)
                } else {
                    chart
                        .frame(height: 180)
                    if points.contains(where: { $0.low != nil }) {
                        HStack(spacing: 16) {
                            HStack(spacing: 6) {
                                Capsule().fill(color).frame(width: 16, height: 3)
                                Text("Average")
                            }
                            HStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 2).fill(color.opacity(0.3)).frame(width: 16, height: 10)
                                Text("Lowest to highest")
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                    }
                }
            }
        }
    }

    /// Zoom to the data range (including the min/max band) so flat-looking variables such as
    /// station pressure still show their shape, while a wind spike automatically expands the axis.
    private var yDomain: ClosedRange<Double> {
        var values: [Double] = []
        for p in points {
            values.append(p.value)
            if let low = p.low { values.append(low) }
            if let high = p.high { values.append(high) }
        }
        guard let lo = values.min(), let hi = values.max() else { return 0...1 }
        let span = hi - lo
        let pad = span > 0 ? span * 0.12 : max(abs(lo) * 0.001, 0.05)
        let lower = lo >= 0 ? max(0, lo - pad) : lo - pad
        return lower...(hi + pad)
    }

    private var chart: some View {
        Chart {
            ForEach(points.indices, id: \.self) { i in
                let p = points[i]
                if let lo = p.low, let hi = p.high {
                    AreaMark(x: .value("Time", p.date), yStart: .value("Low", lo), yEnd: .value("High", hi))
                        .foregroundStyle(color.opacity(0.2))
                        .interpolationMethod(.catmullRom)
                }
                LineMark(x: .value("Time", p.date), y: .value(title, p.value))
                    .foregroundStyle(color)
                    .interpolationMethod(.catmullRom)
            }
            if points.count == 1, let p = points.first {
                PointMark(x: .value("Time", p.date), y: .value(title, p.value))
                    .foregroundStyle(color)
                    .symbolSize(60)
            }
            if let p = selected {
                RuleMark(x: .value("Selected", p.date))
                    .foregroundStyle(.white.opacity(0.5))
                PointMark(x: .value("Selected", p.date), y: .value("Value", p.value))
                    .foregroundStyle(color)
                    .symbolSize(60)
            }
        }
        .chartYScale(domain: yDomain)
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
        .chartOverlay { _ in
            GeometryReader { geo in
                Rectangle()
                    .fill(Color.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                guard geo.size.width > 0, points.count > 1 else { return }
                                let fraction = min(max(value.location.x / geo.size.width, 0), 1)
                                index = Int((fraction * CGFloat(points.count - 1)).rounded())
                            }
                            .onEnded { _ in index = nil }
                    )
            }
        }
    }
}
