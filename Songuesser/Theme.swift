import SwiftUI
import UIKit

enum Theme {
    static let bg = Color(red: 3/255, green: 7/255, blue: 4/255)
    static let accent = Color(red: 0.25, green: 0.9, blue: 0.5)
    static let card = Color.white.opacity(0.06)
}

enum Haptics {
    static var enabled: Bool { UserDefaults.standard.object(forKey: "haptics") as? Bool ?? true }
    static func tap() { if enabled { UIImpactFeedbackGenerator(style: .light).impactOccurred() } }
    static func success() { if enabled { UINotificationFeedbackGenerator().notificationOccurred(.success) } }
    static func error() { if enabled { UINotificationFeedbackGenerator().notificationOccurred(.error) } }
}

private struct ArcadeKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var arcade: Bool {
        get { self[ArcadeKey.self] }
        set { self[ArcadeKey.self] = newValue }
    }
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
        let shape = RoundedRectangle(cornerRadius: arcade ? 4 : 16, style: .continuous)
        content
            .padding(padding)
            .background(Theme.card)
            .overlay(shape.stroke(Color.white.opacity(0.08)))
            .clipShape(shape)
    }
}

extension View {
    func appFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View {
        modifier(AppFont(size: size, weight: weight))
    }
    func card(_ padding: CGFloat = 14) -> some View { modifier(CardStyle(padding: padding)) }
}

struct AppBackground: View {
    var body: some View {
        ZStack {
            Theme.bg
            RadialGradient(colors: [Theme.accent.opacity(0.18), .clear], center: .topTrailing, startRadius: 10, endRadius: 420)
            RadialGradient(colors: [Color.purple.opacity(0.10), .clear], center: .bottomLeading, startRadius: 10, endRadius: 380)
        }
        .ignoresSafeArea()
    }
}

struct Chip: View {
    @Environment(\.arcade) private var arcade
    let title: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button { Haptics.tap(); action() } label: {
            Text(title)
                .appFont(14, .semibold)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(selected ? Theme.accent : Color.white.opacity(0.08))
                .foregroundColor(selected ? .black : .white)
                .clipShape(RoundedRectangle(cornerRadius: arcade ? 3 : 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct PrimaryButton: View {
    @Environment(\.arcade) private var arcade
    let title: String
    let icon: String
    var filled = true
    let action: () -> Void
    var body: some View {
        Button { Haptics.tap(); action() } label: {
            Label(title, systemImage: icon)
                .appFont(16, .bold)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(filled ? Theme.accent : Color.white.opacity(0.1))
                .foregroundColor(filled ? .black : .white)
                .clipShape(RoundedRectangle(cornerRadius: arcade ? 3 : 14, style: .continuous))
                .shadow(color: filled ? Theme.accent.opacity(arcade ? 0.7 : 0.25) : .clear, radius: arcade ? 12 : 8)
        }
        .buttonStyle(.plain)
    }
}
