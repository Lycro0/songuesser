import SwiftUI

/// The app icon's waveform, drawn at any size. `s` is the size the artwork is laid out in.
struct WaveArt: View {
    let size: CGSize
    private let heights: [CGFloat] = [0.17, 0.35, 0.53, 0.29, 0.43, 0.21]

    var body: some View {
        let s = min(size.width, size.height)
        let barW = s * 0.049, pitch = s * 0.088
        HStack(spacing: pitch - barW) {
            ForEach(heights.indices, id: \.self) { i in
                Capsule().fill(Color(red: 0.09, green: 0.09, blue: 0.08)).frame(width: barW, height: s * heights[i])
            }
        }
        .frame(width: size.width, height: size.height)
    }
}

/// Launch intro: the yellow waveform fills the screen, shrinks into the app icon's rounded square, then vanishes into
/// the middle of the screen and the app is revealed. Tap to skip.
struct IntroView: View {
    @Binding var visible: Bool
    @State private var shrink: CGFloat = 0
    @State private var vanish: CGFloat = 0
    @State private var tagline: Double = 0

    var body: some View {
        GeometryReader { geo in
            IntroArt(p: shrink, screen: geo.size)
                .scaleEffect(1 + 0.7 * vanish)
                .opacity(1 - vanish)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .overlay(alignment: .bottom) {
            Text("L Y C R O")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .tracking(4)
                .foregroundStyle(Color(red: 0.09, green: 0.09, blue: 0.08).opacity(0.75))
                .padding(.bottom, 54)
                .opacity(shrink > 0 ? 0 : tagline)
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .onAppear {
            withAnimation(.easeOut(duration: 0.8).delay(0.5)) { tagline = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.4) { withAnimation(.easeInOut(duration: 0.8)) { shrink = 1 } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.3) { withAnimation(.easeIn(duration: 0.45)) { vanish = 1 } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.8) { visible = false }
        }
    }

    private func finish() { withAnimation(.easeOut(duration: 0.25)) { visible = false } }
}

struct IntroArt: View, Animatable {
    var p: CGFloat
    let screen: CGSize
    var animatableData: CGFloat { get { p } set { p = newValue } }

    var body: some View {
        let iconSide: CGFloat = 170
        let w = screen.width + (iconSide - screen.width) * p
        let h = screen.height + (iconSide - screen.height) * p
        let corner = 0 + (iconSide * 0.225 - 0) * p
        let art = CGSize(width: w * (1.45 - 0.45 * p), height: h)
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 1, green: 0.95, blue: 0.62), Color(red: 1, green: 0.89, blue: 0.42)],
                                     startPoint: .top, endPoint: .bottom))
            WaveArt(size: art)
        }
        .frame(width: w, height: h)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}
