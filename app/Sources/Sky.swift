import SwiftUI

enum SkyKind {
    case sun, night, clouds, rain, snow, fog

    static func from(condition: String, phase: DayPhase) -> SkyKind {
        switch condition {
        case "rainy", "pouring", "lightning-rainy", "snowy-rainy": return .rain
        case "snowy": return .snow
        case "fog": return .fog
        case "cloudy", "exceptional": return .clouds
        default:
            if phase == .night { return .night }
            return .sun
        }
    }
}

struct SkyAnimation: View {
    let kind: SkyKind

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                SkyAnimation.draw(kind, in: &context, size: size, t: t)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    static func draw(_ kind: SkyKind, in ctx: inout GraphicsContext, size: CGSize, t: Double) {
        switch kind {
        case .sun:
            drawSun(&ctx, size: size)
        case .night:
            drawStars(&ctx, size: size, t: t)
        case .clouds:
            break
        case .rain:
            drawRain(&ctx, size: size, t: t)
        case .snow:
            drawSnow(&ctx, size: size, t: t)
        case .fog:
            drawFog(&ctx, size: size, t: t)
        }
    }

    private static func drawSun(_ ctx: inout GraphicsContext, size: CGSize) {
        let center = CGPoint(x: size.width * 0.85, y: size.height * 0.1)
        let halo: CGFloat = 170
        ctx.fill(
            Path(ellipseIn: CGRect(x: center.x - halo, y: center.y - halo, width: halo * 2, height: halo * 2)),
            with: .radialGradient(
                Gradient(colors: [Color.white.opacity(0.35), Color.white.opacity(0)]),
                center: center, startRadius: 30, endRadius: halo
            )
        )
        let disc: CGFloat = 38
        ctx.fill(
            Path(ellipseIn: CGRect(x: center.x - disc, y: center.y - disc, width: disc * 2, height: disc * 2)),
            with: .color(Color(red: 1, green: 0.94, blue: 0.7))
        )
    }

    private static func drawRain(_ ctx: inout GraphicsContext, size: CGSize, t: Double) {
        for i in 0..<120 {
            let x = CGFloat(rnd(i, 5)) * size.width
            let speed = 380 + rnd(i, 6) * 250
            let y = CGFloat(wrap(rnd(i, 7) * Double(size.height) + t * speed, Double(size.height) + 40) - 20)
            var path = Path()
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x - 3, y: y + 16))
            ctx.stroke(path, with: .color(.white.opacity(0.35)), lineWidth: 1.2)
        }
    }

    private static func drawSnow(_ ctx: inout GraphicsContext, size: CGSize, t: Double) {
        for i in 0..<70 {
            let drift = 20 * sin(t + Double(i))
            let x = CGFloat(wrap(rnd(i, 8) * Double(size.width) + drift, Double(size.width)))
            let y = CGFloat(wrap(rnd(i, 9) * Double(size.height) + t * (20 + rnd(i, 10) * 25), Double(size.height)))
            let r = CGFloat(1.5 + rnd(i, 14) * 2.5)
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.8)))
        }
    }

    private static func drawStars(_ ctx: inout GraphicsContext, size: CGSize, t: Double) {
        for i in 0..<70 {
            let x = CGFloat(rnd(i, 11)) * size.width
            let y = CGFloat(rnd(i, 12)) * size.height * 0.6
            let twinkle = 0.5 + 0.5 * sin(t * (1 + rnd(i, 13) * 2) + Double(i))
            let r = CGFloat(1.0 + rnd(i, 15) * 0.8)
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                     with: .color(.white.opacity(0.3 + 0.6 * twinkle)))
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
