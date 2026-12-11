import SwiftUI

/// Y2K "Millennium" design language: deep-space indigo, hot pink, cyan, lime,
/// liquid chrome type, glossy bubble buttons and frosted holographic panels.
public enum Y2K {
    public static let space = Color(red: 0.05, green: 0.03, blue: 0.13)
    public static let spaceHi = Color(red: 0.13, green: 0.07, blue: 0.30)
    public static let pink = Color(red: 1.00, green: 0.31, blue: 0.85)
    public static let cyan = Color(red: 0.37, green: 0.95, blue: 1.00)
    public static let lime = Color(red: 0.78, green: 1.00, blue: 0.24)
    public static let lilac = Color(red: 0.79, green: 0.72, blue: 1.00)
    public static let amber = Color(red: 1.00, green: 0.80, blue: 0.30)
    public static let danger = Color(red: 1.00, green: 0.28, blue: 0.40)
    public static let ink = Color.white
    public static let inkMuted = Color(red: 0.78, green: 0.74, blue: 0.95)
    public static let panel = Color.white.opacity(0.07)
    public static let panelStroke = Color.white.opacity(0.16)

    public static let holo = LinearGradient(
        colors: [pink, lilac, cyan, lime, pink],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
    public static let chrome = LinearGradient(
        stops: [
            .init(color: .white, location: 0.0),
            .init(color: Color(red: 0.80, green: 0.84, blue: 0.98), location: 0.40),
            .init(color: Color(red: 0.36, green: 0.34, blue: 0.62), location: 0.52),
            .init(color: Color(red: 0.95, green: 0.80, blue: 1.0), location: 0.62),
            .init(color: .white, location: 1.0),
        ],
        startPoint: .top, endPoint: .bottom
    )

    public static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .black, design: .rounded) }
    public static func label(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font { .system(size: size, weight: weight, design: .rounded) }
    public static func mono(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { .system(size: size, weight: weight, design: .monospaced) }
}

// MARK: - Animated background

public struct Y2KBackground: View {
    public var intensity: Double = 1.0

    public init(intensity: Double = 1.0) { self.intensity = intensity }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                // Sky gradient
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0.04, green: 0.02, blue: 0.12),
                        Color(red: 0.16, green: 0.05, blue: 0.32),
                        Color(red: 0.42, green: 0.08, blue: 0.48),
                    ]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)
                ))

                // Sun glow on the horizon
                let horizon = size.height * 0.62
                let glowRect = CGRect(x: size.width * 0.5 - size.width * 0.45, y: horizon - size.width * 0.32,
                                      width: size.width * 0.9, height: size.width * 0.64)
                ctx.fill(Path(ellipseIn: glowRect), with: .radialGradient(
                    Gradient(colors: [Y2K.pink.opacity(0.45 * intensity), Y2K.pink.opacity(0.0)]),
                    center: CGPoint(x: glowRect.midX, y: glowRect.midY), startRadius: 0, endRadius: glowRect.width * 0.5
                ))

                // Perspective neon grid floor
                var grid = Path()
                let vanish = CGPoint(x: size.width * 0.5, y: horizon)
                for i in -14...14 {
                    let x = size.width * 0.5 + CGFloat(i) * size.width * 0.16
                    grid.move(to: vanish)
                    grid.addLine(to: CGPoint(x: x + (x - vanish.x) * 2.2, y: size.height * 1.2))
                }
                let phase = CGFloat(t.truncatingRemainder(dividingBy: 2.4) / 2.4)
                for j in 0..<14 {
                    let k = (CGFloat(j) + phase) / 14.0
                    let y = horizon + (size.height - horizon) * k * k * 1.3
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: size.width, y: y))
                }
                var floorCtx = ctx
                floorCtx.clip(to: Path(CGRect(x: 0, y: horizon, width: size.width, height: size.height - horizon)))
                floorCtx.stroke(grid, with: .linearGradient(
                    Gradient(colors: [Y2K.cyan.opacity(0.05), Y2K.cyan.opacity(0.5 * intensity)]),
                    startPoint: CGPoint(x: 0, y: horizon), endPoint: CGPoint(x: 0, y: size.height)
                ), lineWidth: 1)

                // Horizon line
                ctx.stroke(Path { p in
                    p.move(to: CGPoint(x: 0, y: horizon)); p.addLine(to: CGPoint(x: size.width, y: horizon))
                }, with: .color(Y2K.pink.opacity(0.7 * intensity)), lineWidth: 1.5)

                // Twinkling sparkles
                var seed: UInt64 = 0x9E3779B97F4A7C15
                func rnd() -> CGFloat {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    return CGFloat((seed >> 33) & 0xFFFFF) / CGFloat(0xFFFFF)
                }
                for _ in 0..<38 {
                    let x = rnd() * size.width
                    let y = rnd() * horizon * 0.95
                    let speed = 0.6 + rnd() * 1.8
                    let off = rnd() * 6.28
                    let tw = (sin(CGFloat(t) * speed + off) + 1) * 0.5
                    let r = 1.5 + rnd() * 4.0 * tw
                    let col: Color = rnd() > 0.5 ? .white : (rnd() > 0.5 ? Y2K.cyan : Y2K.pink)
                    ctx.fill(SparkleShape().path(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                             with: .color(col.opacity(0.25 + 0.65 * tw)))
                }
            }
        }
        .ignoresSafeArea()
    }
}

/// Four-point Y2K sparkle ✦
public struct SparkleShape: Shape {
    public init() {}
    public func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let rx = rect.width / 2, ry = rect.height / 2
        let k: CGFloat = 0.18
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: c.y - ry))
        p.addQuadCurve(to: CGPoint(x: c.x + rx, y: c.y), control: CGPoint(x: c.x + rx * k, y: c.y - ry * k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + ry), control: CGPoint(x: c.x + rx * k, y: c.y + ry * k))
        p.addQuadCurve(to: CGPoint(x: c.x - rx, y: c.y), control: CGPoint(x: c.x - rx * k, y: c.y + ry * k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - ry), control: CGPoint(x: c.x - rx * k, y: c.y - ry * k))
        return p
    }
}

// MARK: - Chrome text

public struct ChromeText: View {
    let text: String
    let size: CGFloat
    public init(_ text: String, size: CGFloat) { self.text = text; self.size = size }

    public var body: some View {
        Text(text)
            .font(Y2K.display(size))
            .tracking(size * 0.04)
            .foregroundStyle(Y2K.chrome)
            .shadow(color: Y2K.pink.opacity(0.9), radius: 0, x: 0, y: size * 0.06)
            .shadow(color: Y2K.cyan.opacity(0.7), radius: size * 0.25)
    }
}

// MARK: - Panels & buttons

public struct HoloPanel<Content: View>: View {
    let padding: CGFloat
    let glow: Color?
    let content: Content

    public init(padding: CGFloat = 14, glow: Color? = nil, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.glow = glow
        self.content = content()
    }

    public var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .environment(\.colorScheme, .dark)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(LinearGradient(colors: [Color.white.opacity(0.10), Color.white.opacity(0.02)],
                                                 startPoint: .top, endPoint: .bottom))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Y2K.holo.opacity(0.55), lineWidth: 1.2)
            )
            .shadow(color: (glow ?? .clear).opacity(0.45), radius: 18)
    }
}

/// Glossy jelly pill button (iMac-G3 era).
public struct GlossyButtonStyle: ButtonStyle {
    var tint: Color
    var fg: Color
    var compact: Bool

    public init(tint: Color = Y2K.pink, fg: Color = .white, compact: Bool = false) {
        self.tint = tint
        self.fg = fg
        self.compact = compact
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Y2K.label(compact ? 11 : 13, .heavy))
            .tracking(0.6)
            .foregroundColor(fg)
            .padding(.horizontal, compact ? 12 : 18)
            .padding(.vertical, compact ? 6 : 10)
            .background(
                ZStack {
                    Capsule().fill(LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.55)],
                                                  startPoint: .top, endPoint: .bottom))
                    // Glossy top highlight
                    GeometryReader { geo in
                        Capsule()
                            .fill(LinearGradient(colors: [Color.white.opacity(0.75), Color.white.opacity(0.05)],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(width: geo.size.width - 10, height: geo.size.height * 0.48)
                            .offset(x: 5, y: 2)
                    }
                }
            )
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.55), lineWidth: 1))
            .shadow(color: tint.opacity(configuration.isPressed ? 0.2 : 0.6), radius: configuration.isPressed ? 4 : 10)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

public struct GhostButtonStyle: ButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Y2K.label(11, .bold))
            .foregroundColor(Y2K.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.white.opacity(configuration.isPressed ? 0.18 : 0.08)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
    }
}

/// Small rounded tag like "LV 4" or "1850".
public struct Y2KTag: View {
    let text: String
    let color: Color
    public init(_ text: String, color: Color = Y2K.cyan) { self.text = text; self.color = color }
    public var body: some View {
        Text(text)
            .font(Y2K.mono(10, .bold))
            .foregroundColor(Y2K.space)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(color))
    }
}

/// Glowing progress bar (XP etc.).
public struct NeonBar: View {
    let value: Double
    let colors: [Color]
    public init(value: Double, colors: [Color] = [Y2K.cyan, Y2K.pink]) { self.value = value; self.colors = colors }
    public var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.10))
                Capsule()
                    .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(6, geo.size.width * CGFloat(min(1, max(0, value)))))
                    .shadow(color: colors.last!.opacity(0.8), radius: 6)
            }
        }
        .frame(height: 8)
    }
}

/// Circular boss/player avatar with gradient ring.
public struct AvatarBadge: View {
    let symbol: String
    let colors: (Color, Color)
    let size: CGFloat
    public init(symbol: String, colors: (Color, Color), size: CGFloat = 40) {
        self.symbol = symbol; self.colors = colors; self.size = size
    }
    public var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [colors.0, colors.1], startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().fill(LinearGradient(colors: [Color.white.opacity(0.55), .clear], startPoint: .top, endPoint: .center))
                .padding(size * 0.06)
            Image(systemName: symbol)
                .font(.system(size: size * 0.44, weight: .bold))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(Color.white.opacity(0.7), lineWidth: 1.5))
        .shadow(color: colors.1.opacity(0.7), radius: 10)
    }
}
