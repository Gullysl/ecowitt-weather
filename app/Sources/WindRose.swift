import SwiftUI

enum WindRoseData {
    /// Share of time the wind came from each of eight directions, north first.
    /// Each value is relative to the busiest direction (0...1). Calm readings are ignored.
    static func shares(_ history: History) -> [Double] {
        var counts = Array(repeating: 0.0, count: 8)
        for p in history.points {
            guard let dir = p.metrics["wind_dir"]?.avg,
                  let speed = p.metrics["wind_mph"]?.avg, speed >= 1 else { continue }
            counts[index(dir)] += 1
        }
        let top = counts.max() ?? 0
        return top > 0 ? counts.map { $0 / top } : counts
    }

    static func dominant(_ history: History) -> (index: Int, percent: Int)? {
        var counts = Array(repeating: 0.0, count: 8)
        var total = 0.0
        for p in history.points {
            guard let dir = p.metrics["wind_dir"]?.avg,
                  let speed = p.metrics["wind_mph"]?.avg, speed >= 1 else { continue }
            counts[index(dir)] += 1
            total += 1
        }
        guard total > 0, let top = counts.indices.max(by: { counts[$0] < counts[$1] }) else { return nil }
        return (top, Int((counts[top] / total * 100).rounded()))
    }

    static func index(_ degrees: Double) -> Int {
        Int(((degrees.truncatingRemainder(dividingBy: 360) + 360 + 22.5) / 45).rounded(.down)) % 8
    }
}

struct WindRose: View {
    let shares: [Double]
    let current: Double?
    var size: CGFloat = 180

    var body: some View {
        ZStack {
            Canvas { ctx, canvasSize in
                let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
                let outer = min(canvasSize.width, canvasSize.height) / 2 - 6

                for ring in 1...3 {
                    let r = outer * CGFloat(ring) / 3
                    ctx.stroke(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                               with: .color(.white.opacity(0.14)), lineWidth: 0.8)
                }

                for i in 0..<8 where i < shares.count && shares[i] > 0 {
                    let r = outer * (0.18 + 0.8 * CGFloat(shares[i]))
                    var petal = Path()
                    petal.move(to: center)
                    for step in 0...10 {
                        let bearing = Double(i) * 45 - 22.5 + Double(step) * 4.5
                        petal.addLine(to: WindRose.point(center, r, bearing))
                    }
                    petal.closeSubpath()
                    ctx.fill(petal, with: .radialGradient(
                        Gradient(colors: [Color.cyan.opacity(0.15), Color.cyan.opacity(0.35 + 0.5 * shares[i])]),
                        center: center, startRadius: 0, endRadius: r
                    ))
                }

                if let current {
                    let tip = WindRose.point(center, outer * 0.62, current + 180)
                    var needle = Path()
                    needle.move(to: center)
                    needle.addLine(to: tip)
                    ctx.stroke(needle, with: .color(.white), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    let dot = CGRect(x: center.x - 4, y: center.y - 4, width: 8, height: 8)
                    ctx.fill(Path(ellipseIn: dot), with: .color(.white))
                }
            }

            Text(Compass.label(0, words: false)).offset(y: -size / 2 + 10).fontWeight(.bold)
            Text(Compass.label(90, words: false)).offset(x: size / 2 - 10)
            Text(Compass.label(180, words: false)).offset(y: size / 2 - 10)
            Text(Compass.label(270, words: false)).offset(x: -size / 2 + 10)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.white)
        .frame(width: size, height: size)
    }

    private static func point(_ center: CGPoint, _ r: CGFloat, _ bearing: Double) -> CGPoint {
        let rad = bearing * Double.pi / 180
        return CGPoint(x: center.x + r * CGFloat(sin(rad)), y: center.y - r * CGFloat(cos(rad)))
    }
}
