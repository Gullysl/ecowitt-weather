import SwiftUI

enum SkyKind {
    case sun, night, partlyNight, clouds, rain, snow, fog

    static func from(condition: String, phase: DayPhase) -> SkyKind {
        switch condition {
        case "rainy", "pouring", "lightning-rainy": return .rain
        case "snowy", "snowy-rainy": return .snow
        case "fog": return .fog
        case "cloudy", "exceptional": return .clouds
        case "partlycloudy":
            return phase == .night ? .partlyNight : .sun
        default:
            if phase == .night { return .night }
            return .sun
        }
    }
}

struct SkyAnimation: View {
    let kind: SkyKind
    var rainRate: Double = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let intensity = SkyAnimation.intensity(kind: kind, rainRate: rainRate)
            Canvas { context, size in
                SkyAnimation.draw(kind, intensity: intensity, in: &context, size: size, t: t)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// 0 = barely there, 1 = heavy. Uses the station's actual rain rate (in/h), on a log scale
    /// so drizzle is sparse and a downpour is dense without ever becoming a white-out.
    static func intensity(kind: SkyKind, rainRate: Double) -> Double {
        guard kind == .rain || kind == .snow else { return 0 }
        let rate = max(0, rainRate)
        if rate <= 0 { return 0.35 }
        return min(1.0, log10(1 + rate * 200) / log10(41))
    }

    static func draw(_ kind: SkyKind, intensity: Double, in ctx: inout GraphicsContext, size: CGSize, t: Double) {
        switch kind {
        case .sun:
            break
        case .night:
            drawStars(&ctx, size: size, t: t, count: 70, opacityScale: 1.0)
        case .partlyNight:
            drawStars(&ctx, size: size, t: t, count: 28, opacityScale: 0.65)
        case .clouds:
            break
        case .rain:
            drawRain(&ctx, size: size, t: t, intensity: intensity)
        case .snow:
            drawSnow(&ctx, size: size, t: t, intensity: intensity)
        case .fog:
            drawFog(&ctx, size: size, t: t)
        }
    }

    private static func drawRain(_ ctx: inout GraphicsContext, size: CGSize, t: Double, intensity: Double) {
        let count = 26 + Int((150 * intensity).rounded())
        let baseSpeed = 260 + intensity * 480
        let length = CGFloat(10 + intensity * 11)
        let lineWidth = CGFloat(0.9 + intensity * 0.55)
        let opacity = 0.22 + intensity * 0.26
        for i in 0..<count {
            let x = CGFloat(rnd(i, 5)) * size.width
            let speed = baseSpeed + rnd(i, 6) * 220
            let y = CGFloat(wrap(rnd(i, 7) * Double(size.height) + t * speed, Double(size.height) + 40) - 20)
            var path = Path()
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x - length * 0.18, y: y + length))
            ctx.stroke(path, with: .color(.white.opacity(opacity)), lineWidth: lineWidth)
        }
    }

    private static func drawSnow(_ ctx: inout GraphicsContext, size: CGSize, t: Double, intensity: Double) {
        let count = 24 + Int((65 * intensity).rounded())
        let speedBase = 14 + intensity * 32
        let opacity = 0.45 + intensity * 0.4
        for i in 0..<count {
            let drift = 20 * sin(t + Double(i))
            let x = CGFloat(wrap(rnd(i, 8) * Double(size.width) + drift, Double(size.width)))
            let y = CGFloat(wrap(rnd(i, 9) * Double(size.height) + t * (speedBase + rnd(i, 10) * 25), Double(size.height)))
            let r = CGFloat(1.3 + intensity * 0.9 + rnd(i, 14) * 2.0)
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(opacity)))
        }
    }

    private static func drawStars(_ ctx: inout GraphicsContext, size: CGSize, t: Double, count: Int, opacityScale: Double) {
        for i in 0..<count {
            let x = CGFloat(rnd(i, 11)) * size.width
            let y = CGFloat(rnd(i, 12)) * size.height * 0.6
            let twinkle = 0.5 + 0.5 * sin(t * (1 + rnd(i, 13) * 2) + Double(i))
            let r = CGFloat(1.0 + rnd(i, 15) * 0.8)
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                     with: .color(.white.opacity((0.3 + 0.6 * twinkle) * opacityScale)))
        }
    }

    private static func drawFog(_ ctx: inout GraphicsContext, size: CGSize, t: Double) {
        for i in 0..<4 {
            let speed = 3 + rnd(i, 16) * 3
            let offset = CGFloat(wrap(rnd(i, 17) * Double(size.width) + t * speed, Double(size.width)))
            let y = size.height * CGFloat(0.15 + 0.2 * Double(i))
            let rect = CGRect(x: offset - size.width, y: y, width: size.width * 2, height: size.height * 0.12)
            ctx.fill(Path(rect), with: .linearGradient(
                Gradient(colors: [.white.opacity(0), .white.opacity(0.16), .white.opacity(0)]),
                startPoint: CGPoint(x: rect.minX, y: rect.midY),
                endPoint: CGPoint(x: rect.maxX, y: rect.midY)
            ))
        }
    }

    private static func rnd(_ i: Int, _ salt: Double) -> Double {
        let x = sin(Double(i) * 12.9898 + salt * 78.233) * 43758.5453
        return x - floor(x)
    }

    private static func wrap(_ value: Double, _ modulus: Double) -> Double {
        let r = value.truncatingRemainder(dividingBy: modulus)
        return r < 0 ? r + modulus : r
    }
}
