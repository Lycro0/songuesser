import SwiftUI
import UIKit

enum Theme {
    static let bg = Color(red: 3/255, green: 7/255, blue: 4/255)
    static let accent = Color(red: 0.25, green: 0.9, blue: 0.5)
    static let card = Color.white.opacity(0.06)

    /// A bright accent that slowly drifts through every hue (one full loop per minute), starting near green.
    static func shifting(at date: Date) -> Color {
        let t = date.timeIntervalSinceReferenceDate / 60
        let hue = (0.38 + t).truncatingRemainder(dividingBy: 1)
        return Color(hue: hue, saturation: 0.72, brightness: 0.95)
    }
}

enum Haptics {
    static var enabled: Bool { UserDefaults.standard.object(forKey: "haptics") as? Bool ?? true }
    static func tap() { if enabled { UIImpactFeedbackGenerator(style: .light).impactOccurred() } }
    static func success() { if enabled { UINotificationFeedbackGenerator().notificationOccurred(.success) } }
    static func error() { if enabled { UINotificationFeedbackGenerator().notificationOccurred(.error) } }

    /// Verdict buzz at the moment the colour starts spreading.
    static func pulse(good: Bool) {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(good ? .success : .error)
    }

    /// Ticks while the colour spreads across the screen: a rising swell when right, a fading thud when wrong.
    static func spread(good: Bool) {
        guard enabled else { return }
        Task { @MainActor in
            let g = UIImpactFeedbackGenerator(style: good ? .rigid : .heavy)
            g.prepare()
            let steps = 14
            for i in 0..<steps {
                let f = Double(i) / Double(steps - 1)
                g.impactOccurred(intensity: good ? 0.2 + 0.8 * f : 1.0 - 0.8 * f)
                try? await Task.sleep(nanoseconds: UInt64((good ? 90_000_000 : 70_000_000) + (good ? 0 : Int(f * 60_000_000))))
            }
        }
    }
}

/// Groups glass shapes so iOS 26 renders them in one pass (smoother, and they blend nicely).
struct GlassGroup<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder var content: () -> Content
    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content() }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

// MARK: - Environment

private struct ArcadeKey: EnvironmentKey { static let defaultValue = false }
private struct DriftKey: EnvironmentKey { static let defaultValue = false }
private struct AccentKey: EnvironmentKey { static let defaultValue = Theme.accent }
extension EnvironmentValues {
    var arcade: Bool {
        get { self[ArcadeKey.self] }
        set { self[ArcadeKey.self] = newValue }
    }
    /// The app's accent. Turns into the album cover's colour on the result screen.
    var appDrift: Bool {
        get { self[DriftKey.self] }
        set { self[DriftKey.self] = newValue }
    }
    var appAccent: Color {
        get { self[AccentKey.self] }
        set { self[AccentKey.self] = newValue }
    }
}

// MARK: - Liquid Glass

#if compiler(>=6.2)
@available(iOS 26.0, *)
private func makeGlass(tint: Color?, interactive: Bool) -> Glass {
    var g = Glass.regular
    if let tint { g = g.tint(tint) }
    if interactive { g = g.interactive() }
    return g
}
#endif

extension View {
    /// Liquid Glass on iOS 26+, frosted material on older iOS.
    @ViewBuilder
    func glass<S: Shape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.contentShape(shape).glassEffect(makeGlass(tint: tint, interactive: interactive), in: shape)
        } else {
            self.fallbackGlass(shape, tint: tint)
        }
        #else
        self.fallbackGlass(shape, tint: tint)
        #endif
    }

    fileprivate func fallbackGlass<S: Shape>(_ shape: S, tint: Color?) -> some View {
        self
            .contentShape(shape)
            .background(.ultraThinMaterial, in: shape)
            .background(tint.map { $0.opacity(0.7) } ?? Color.clear, in: shape)
            .overlay(shape.stroke(Color.white.opacity(0.12)))
    }

    func appFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View {
        modifier(AppFont(size: size, weight: weight))
    }
    func card(_ padding: CGFloat = 14) -> some View { modifier(CardStyle(padding: padding)) }
}

struct AppFont: ViewModifier {
    @Environment(\.arcade) private var arcade
    let size: CGFloat
    let weight: Font.Weight
    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight, design: arcade ? .monospaced : .rounded))
    }
}

struct CardStyle: ViewModifier {
    @Environment(\.arcade) private var arcade
    let padding: CGFloat
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .glass(RoundedRectangle(cornerRadius: arcade ? 4 : 20, style: .continuous))
    }
}

struct AppBackground: View {
    @Environment(\.appAccent) private var envAccent
    @Environment(\.appDrift) private var drift
    var body: some View {
        if drift {
            // The colour drift lives here, so only this one cheap view redraws, not the whole app.
            TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
                layers(Theme.shifting(at: ctx.date))
                    .animation(.linear(duration: 0.1), value: ctx.date)
            }
        } else {
            layers(envAccent)
        }
    }

    private func layers(_ accent: Color) -> some View {
        ZStack {
            Theme.bg
            RadialGradient(colors: [accent.opacity(0.38), .clear], center: .topTrailing, startRadius: 10, endRadius: 480)
            RadialGradient(colors: [accent.opacity(0.20), .clear], center: .bottomLeading, startRadius: 10, endRadius: 420)
            RadialGradient(colors: [Color.purple.opacity(0.14), .clear], center: .center, startRadius: 10, endRadius: 360)
        }
        .ignoresSafeArea()
    }
}

struct Chip: View {
    @Environment(\.arcade) private var arcade
    @Environment(\.appAccent) private var accent
    let title: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button { Haptics.tap(); action() } label: {
            Text(title)
                .appFont(14, .semibold)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .foregroundColor(.white)
                .glass(RoundedRectangle(cornerRadius: arcade ? 3 : 20, style: .continuous),
                       tint: selected ? accent : nil, interactive: true)
        }
        .buttonStyle(.plain)
    }
}

struct PrimaryButton: View {
    @Environment(\.arcade) private var arcade
    @Environment(\.appAccent) private var accent
    let title: String
    let icon: String
    var filled = true
    let action: () -> Void
    var body: some View {
        Button { Haptics.tap(); action() } label: {
            Label(title, systemImage: icon)
                .appFont(16, .bold)
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundColor(.white)
                .glass(RoundedRectangle(cornerRadius: arcade ? 3 : 18, style: .continuous),
                       tint: filled ? accent : nil, interactive: true)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Album cover colour

enum CoverColor {
    /// A darkened (or, for very dark covers, brightened) version of the cover colour used as the screen tint,
    /// so text and controls on top stay readable.
    static func shade(_ c: Color) -> Color {
        var h: CGFloat = 0, sat: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(c).getHue(&h, saturation: &sat, brightness: &b, alpha: &a)
        let target = b > 0.3 ? 0.3 : 0.22
        return Color(hue: Double(h), saturation: Double(min(1, sat * 0.95 + 0.05)), brightness: target)
    }

    /// Light tint of the cover hue, for text on the app's normal dark background.
    static func light(_ c: Color?) -> Color {
        guard let c else { return .white }
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(c).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return Color(hue: Double(h), saturation: Double(min(s, 0.18)), brightness: 1.0)
    }

    /// Same hue as the cover colour, darkened on bright covers and brightened on dark ones so text always has good contrast.
    static func text(on c: Color) -> Color {
        var h: CGFloat = 0, sat: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(c).getHue(&h, saturation: &sat, brightness: &b, alpha: &a)
        var r: CGFloat = 0, g: CGFloat = 0, bl: CGFloat = 0
        UIColor(c).getRed(&r, green: &g, blue: &bl, alpha: &a)
        let lum = 0.2126 * r + 0.7152 * g + 0.0722 * bl
        if lum > 0.38 {
            return Color(hue: Double(h), saturation: Double(min(1, sat * 0.9 + 0.1)), brightness: 0.12)
        }
        return Color(hue: Double(h), saturation: Double(min(sat, 0.25)), brightness: 1.0)
    }

    /// Picks the most prominent vivid colour of an image and lifts it so it works as an accent on a dark background.
    static func dominant(_ image: UIImage) -> Color? {
        guard let cg = image.cgImage else { return nil }
        let w = 40, h = 40
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

        var weight = [Double](repeating: 0, count: 12)
        var sumS = [Double](repeating: 0, count: 12)
        var sumB = [Double](repeating: 0, count: 12)
        var totalS = 0.0
        for i in 0..<(w * h) {
            let r = CGFloat(px[i * 4]) / 255, g = CGFloat(px[i * 4 + 1]) / 255, b = CGFloat(px[i * 4 + 2]) / 255
            var hue: CGFloat = 0, sat: CGFloat = 0, bri: CGFloat = 0, a: CGFloat = 0
            UIColor(red: r, green: g, blue: b, alpha: 1).getHue(&hue, saturation: &sat, brightness: &bri, alpha: &a)
            totalS += Double(sat)
            guard bri > 0.15 else { continue }
            let bin = min(11, Int(hue * 12))
            weight[bin] += Double(sat * bri) + 0.01
            sumS[bin] += Double(sat); sumB[bin] += Double(bri)
        }
        // Mostly grey artwork: use a soft neutral accent.
        if totalS / Double(w * h) < 0.12 { return Color(hue: 0, saturation: 0, brightness: 0.85) }
        guard let best = weight.indices.max(by: { weight[$0] < weight[$1] }), weight[best] > 0 else { return nil }
        let hue = (Double(best) * 30 + 15) / 360
        let avgS = sumS[best] / max(1, Double(binCount(px, w * h, best)))
        let avgB = sumB[best] / max(1, Double(binCount(px, w * h, best)))
        return Color(hue: hue, saturation: min(1, max(0.5, avgS)), brightness: max(0.72, min(1, avgB + 0.1)))
    }

    private static func binCount(_ px: [UInt8], _ n: Int, _ bin: Int) -> Int {
        var c = 0
        for i in 0..<n {
            let r = CGFloat(px[i * 4]) / 255, g = CGFloat(px[i * 4 + 1]) / 255, b = CGFloat(px[i * 4 + 2]) / 255
            var hue: CGFloat = 0, sat: CGFloat = 0, bri: CGFloat = 0, a: CGFloat = 0
            UIColor(red: r, green: g, blue: b, alpha: 1).getHue(&hue, saturation: &sat, brightness: &bri, alpha: &a)
            if bri > 0.15 && min(11, Int(hue * 12)) == bin { c += 1 }
        }
        return c
    }
}
