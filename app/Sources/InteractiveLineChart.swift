import Charts
import SwiftUI

struct ChartSeries: Identifiable {
    let id: String
    let color: Color
    let points: [ChartPoint]
}

/// A time-series line chart with Apple-style inspection: tap or drag to inspect, pinch to zoom,
/// drag to pan while zoomed, and a small reset control to return to the full range.
struct InteractiveLineChart: View {
    let series: [ChartSeries]
    let band: Bool
    let decimals: Int
    let minimumPad: Double
    let height: CGFloat
    var bars: Bool = false
    var direction: Bool = false
    @Binding var selectedDate: Date?

    @State private var zoom: CGFloat = 1
    @State private var center: CGFloat = 0.5
    @State private var pinchStartZoom: CGFloat?
    @State private var panStartCenter: CGFloat?
    @State private var dragIsHorizontal: Bool?

    private let maxZoom: CGFloat = 12

    private var allDates: [Date] {
        series.flatMap { $0.points.map(\.date) }
    }

    private var fullStart: Date {
        allDates.min() ?? Date()
    }

    private var fullEnd: Date {
        allDates.max() ?? Date()
    }

    private var visibleDomain: ClosedRange<Date> {
        let fullSpan = max(fullEnd.timeIntervalSince(fullStart), 60)
        let visibleSpan = fullSpan / Double(zoom)
        let centerTime = fullStart.timeIntervalSince1970 + Double(center) * fullSpan
        let start = centerTime - visibleSpan / 2
        return Date(timeIntervalSince1970: start)...Date(timeIntervalSince1970: start + visibleSpan)
    }

    private var zoomed: Bool { zoom > 1.02 }

    private var yDomain: ClosedRange<Double> {
        if direction { return 0...360 }
        let visible = visibleDomain
        let margin = visible.upperBound.timeIntervalSince(visible.lowerBound) * 0.1
        let loDate = visible.lowerBound.addingTimeInterval(-margin)
        let hiDate = visible.upperBound.addingTimeInterval(margin)
        var values: [Double] = []
        for s in series {
            for p in s.points where p.date >= loDate && p.date <= hiDate {
                values.append(p.value)
                if band, let low = p.low { values.append(low) }
                if band, let high = p.high { values.append(high) }
            }
        }
        if values.isEmpty {
            for s in series {
                for p in s.points {
                    values.append(p.value)
                    if band, let low = p.low { values.append(low) }
                    if band, let high = p.high { values.append(high) }
                }
            }
        }
        guard let lo = values.min(), let hi = values.max() else { return 0...1 }
        let span = hi - lo
        let pad = span > 0 ? span * 0.15 : max(abs(lo) * 0.001, minimumPad)
        let lower = lo >= 0 ? max(0, lo - pad) : lo - pad
        return lower...(hi + pad)
    }

    /// Only points inside the current zoom window are drawn, so nothing can spill past the
    /// plot edges (and axes stay visible on iOS 16, where chartPlotStyle clipping hid them).
    private func visiblePoints(_ s: ChartSeries) -> [ChartPoint] {
        let domain = visibleDomain
        return s.points.filter { $0.date >= domain.lowerBound && $0.date <= domain.upperBound }
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Chart {
                ForEach(Array(series.enumerated()), id: \.element.id) { _, s in
                    let points = visiblePoints(s)
                    if bars {
                        ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                            BarMark(
                                x: .value("Time", p.date),
                                y: .value("Value", p.value)
                            )
                            .foregroundStyle(s.color.gradient)
                            .cornerRadius(1.5)
                        }
                    } else {
                        if band {
                            ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                                if let low = p.low, let high = p.high {
                                    AreaMark(
                                        x: .value("Time", p.date),
                                        yStart: .value("Low", low),
                                        yEnd: .value("High", high)
                                    )
                                    .foregroundStyle(s.color.opacity(0.2))
                                    .interpolationMethod(.monotone)
                                }
                            }
                        }
                        ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                            LineMark(
                                x: .value("Time", p.date),
                                y: .value("Value", p.value),
                                series: .value("Series", s.id)
                            )
                            .foregroundStyle(s.color)
                            .interpolationMethod(.monotone)
                        }
                        if points.count == 1, let p = points.first {
                            PointMark(x: .value("Time", p.date), y: .value("Value", p.value))
                                .foregroundStyle(s.color)
                                .symbolSize(55)
                        }
                    }
                }
                if let selectedDate, let date = nearestDate(to: selectedDate) {
                    RuleMark(x: .value("Selected", date))
                        .foregroundStyle(.white.opacity(0.35))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    ForEach(Array(series.enumerated()), id: \.element.id) { _, s in
                        let points = visiblePoints(s)
                        if let p = points.min(by: {
                            abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))
                        }) {
                            PointMark(x: .value("Selected", p.date), y: .value("Value", p.value))
                                .foregroundStyle(.white)
                                .symbolSize(55)
                        }
                    }
                }
            }
            .chartXScale(domain: visibleDomain)
            .chartYScale(domain: yDomain)
            .chartYAxis {
                if direction {
                    AxisMarks(position: .leading, values: [0.0, 90.0, 180.0, 270.0, 360.0]) { value in
                        AxisGridLine().foregroundStyle(.white.opacity(0.15))
                        AxisValueLabel {
                            if let v = value.as(Double.self) {
                                Text(Compass.label(v, words: false))
                            }
                        }
                    }
                } else {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                        AxisGridLine().foregroundStyle(.white.opacity(0.15))
                        AxisValueLabel {
                            if let v = value.as(Double.self) {
                                Text(String(format: "%.\(decimals)f", v))
                            }
                        }
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: axisDates) { value in
                    AxisGridLine().foregroundStyle(.white.opacity(0.12))
                    if let date = value.as(Date.self) {
                        AxisValueLabel { Text(axisLabel(date)) }
                    }
                }
            }
            .frame(height: height)
            .chartOverlay { proxy in
                GeometryReader { geo in
                    ChartInteractionView(
                        onTap: { location in
                            select(proxy: proxy, geo: geo, x: location.x)
                        },
                        onPanBegan: {
                            dragIsHorizontal = nil
                            panStartCenter = nil
                        },
                        onPanChanged: { location, translation in
                            if dragIsHorizontal == nil {
                                let dx = abs(translation.x)
                                let dy = abs(translation.y)
                                if dx < 4 && dy < 4 { return }
                                // Let vertical swipes scroll the page instead of marking the chart.
                                dragIsHorizontal = dx > dy * 1.15
                            }
                            guard dragIsHorizontal == true else { return }
                            if zoomed {
                                let plot = geo[proxy.plotAreaFrame]
                                if panStartCenter == nil { panStartCenter = center }
                                let delta = -Double(translation.x / max(plot.width, 1)) / Double(zoom)
                                center = clampCenter((panStartCenter ?? center) + delta, zoom: zoom)
                            } else {
                                select(proxy: proxy, geo: geo, x: location.x)
                            }
                        },
                        onPanEnded: {
                            panStartCenter = nil
                            dragIsHorizontal = nil
                        },
                        onPinchChanged: { scale in
                            if pinchStartZoom == nil { pinchStartZoom = zoom }
                            let newZoom = min(max((pinchStartZoom ?? zoom) * scale, 1), maxZoom)
                            zoom = newZoom
                            center = clampCenter(center, zoom: newZoom)
                        },
                        onPinchEnded: {
                            pinchStartZoom = nil
                            if zoom <= 1.02 {
                                zoom = 1
                                center = 0.5
                            }
                        }
                    )
                    .frame(width: geo.size.width, height: geo.size.height)
                }
            }

            if zoomed {
                Button {
                    withAnimation(.easeOut(duration: 0.2)) {
                        zoom = 1
                        center = 0.5
                        pinchStartZoom = nil
                        panStartCenter = nil
                    }
                } label: {
                    Label(L10n.tr("Reset zoom"), systemImage: "arrow.counterclockwise")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .padding(4)
            }
        }
    }

    /// Explicit ticks kept inside the plot with edge margins, so labels are never dropped or
    /// clipped on narrower phones and both ends of the data are labelled.
    private var axisDates: [Date] {
        let domain = visibleDomain
        let start = domain.lowerBound.timeIntervalSince1970
        let end = domain.upperBound.timeIntervalSince1970
        let span = end - start
        let step: TimeInterval
        if span <= 3 * 3600 {
            step = 1800
        } else if span <= 8 * 3600 {
            step = 3600
        } else if span <= 36 * 3600 {
            step = 4 * 3600
        } else if span <= 10 * 86400 {
            step = 2 * 86400
        } else {
            step = max(7 * 86400, span / 5)
        }
        let margin = span <= 36 * 3600 ? span * 0.04 : span * 0.06
        let dayStart = Calendar.current.startOfDay(for: domain.lowerBound).timeIntervalSince1970
        var tick = dayStart + ceil((start + margin - dayStart) / step) * step
        var dates: [Date] = []
        while tick <= end - margin && dates.count < 8 {
            dates.append(Date(timeIntervalSince1970: tick))
            tick += step
        }
        return dates
    }

    /// Compact axis labels that fit the chart width: hours for a day, weekday/date for a week,
    /// and month/year for longer ranges.
    private func axisLabel(_ date: Date) -> String {
        let span = visibleDomain.upperBound.timeIntervalSince(visibleDomain.lowerBound)
        let f = DateFormatter()
        f.locale = AppLanguage.saved.locale
        if span <= 4 * 3600 {
            f.setLocalizedDateFormatFromTemplate("j:mm")
        } else if span <= 36 * 3600 {
            f.setLocalizedDateFormatFromTemplate("j")
        } else if span <= 10 * 86400 {
            f.setLocalizedDateFormatFromTemplate("EEE d")
        } else if span <= 300 * 86400 {
            f.setLocalizedDateFormatFromTemplate("d MMM")
        } else {
            f.setLocalizedDateFormatFromTemplate("MMM yyyy")
        }
        return f.string(from: date)
    }

    private func select(proxy: ChartProxy, geo: GeometryProxy, x: CGFloat) {
        let plot = geo[proxy.plotAreaFrame]
        let localX = x - plot.origin.x
        guard localX >= 0, localX <= plot.width,
              let date: Date = proxy.value(atX: localX) else { return }
        selectedDate = nearestDate(to: date)
    }

    private func nearestDate(to date: Date) -> Date? {
        allDates.min(by: {
            abs($0.timeIntervalSince(date)) < abs($1.timeIntervalSince(date))
        })
    }

    private func clampCenter(_ c: CGFloat, zoom z: CGFloat) -> CGFloat {
        let half = 0.5 / max(z, 1)
        return min(max(c, half), 1 - half)
    }
}

/// A sensible minimum amount of vertical padding for a chart's units, so a flat-looking
/// variable (such as station pressure) still shows its shape.
func chartMinimumPad(for unit: String) -> Double {
    let u = unit.lowercased()
    if u.contains("inhg") { return 0.02 }
    if u.contains("hpa") { return 0.5 }
    if u.contains("°f") { return 0.5 }
    if u.contains("°c") { return 0.3 }
    if u.contains("w/m") { return 10 }
    if u.contains("uv") { return 0.2 }
    if u.contains("mph") || u.contains("km/h") || u.contains("m/s") { return 0.5 }
    if u.contains("mm") { return 0.2 }
    if u.contains("in") { return 0.01 }
    if u == "%" { return 1 }
    return 0.1
}

/// UIKit gesture overlay so chart scrubbing/pinching can coexist with the page's scroll view:
/// vertical drags pass through to scrolling, horizontal drags inspect/pan the chart.
private struct ChartInteractionView: UIViewRepresentable {
    let onTap: (CGPoint) -> Void
    let onPanBegan: () -> Void
    let onPanChanged: (CGPoint, CGPoint) -> Void
    let onPanEnded: () -> Void
    let onPinchChanged: (CGFloat) -> Void
    let onPinchEnded: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isOpaque = false

        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        pan.minimumNumberOfTouches = 1
        pan.maximumNumberOfTouches = 1
        pan.cancelsTouchesInView = false
        pan.delegate = context.coordinator
        view.addGestureRecognizer(pan)

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)

        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePinch(_:)))
        pinch.cancelsTouchesInView = false
        pinch.delegate = context.coordinator
        view.addGestureRecognizer(pinch)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: ChartInteractionView

        init(_ parent: ChartInteractionView) {
            self.parent = parent
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            parent.onTap(gesture.location(in: gesture.view))
        }

        @objc func handlePan(_ gesture: UIPanGestureRecognizer) {
            let view = gesture.view
            switch gesture.state {
            case .began:
                parent.onPanBegan()
            case .changed:
                parent.onPanChanged(gesture.location(in: view), gesture.translation(in: view))
            case .ended, .cancelled, .failed:
                parent.onPanEnded()
            default:
                break
            }
        }

        @objc func handlePinch(_ gesture: UIPinchGestureRecognizer) {
            switch gesture.state {
            case .began, .changed:
                parent.onPinchChanged(gesture.scale)
            case .ended, .cancelled, .failed:
                parent.onPinchEnded()
            default:
                break
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }
    }
}
