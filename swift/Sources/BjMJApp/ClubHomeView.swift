import SwiftUI
import ImageIO

struct ClubHomeView: View {
    let canResume: Bool
    let enter: () -> Void

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let horizontal = size.width >= 560 && size.width > size.height * 1.12
            let shallow = size.height < 460
            let inset = min(64, max(20, size.width * 0.048))

            VStack(spacing: shallow ? 7 : 17) {
                masthead(compact: shallow)
                if horizontal {
                    HStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: shallow ? 20 : 36) {
                            gameTitle(size: min(90, size.width * 0.075, size.height * 0.145), stacked: true)
                            enterButton.frame(maxWidth: 250)
                        }
                        .frame(width: min(380, size.width * 0.33), alignment: .leading)
                        sculpture
                    }
                } else {
                    VStack(alignment: .leading, spacing: min(24, max(12, size.height * 0.024))) {
                        sculpture
                        gameTitle(size: min(74, size.width * 0.139), stacked: false)
                        enterButton.frame(maxWidth: 490)
                    }
                }
            }
            .frame(maxWidth: 1320)
            .padding(.horizontal, inset)
            .padding(.top, shallow ? 5 : min(27, size.height * 0.026))
            .padding(.bottom, shallow ? 9 : min(40, size.height * 0.045))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundColor(MahjongPalette.ivory)
        .background(ClubRoomLight().ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private func masthead(compact: Bool) -> some View {
        VStack(spacing: compact ? 6 : 13) {
            HStack(spacing: 10) {
                ClubCrest().frame(width: compact ? 29 : 34, height: compact ? 29 : 34)
                Text("黔山牌社").font(MahjongPalette.title(compact ? 19 : 22)).tracking(2)
                Spacer()
                Text("单机麻将").font(.system(size: 12, weight: .medium)).tracking(2)
                    .foregroundColor(MahjongPalette.secondaryText)
            }
            Rectangle()
                .fill(LinearGradient(colors: [MahjongPalette.goldSoft.opacity(0.65), MahjongPalette.goldSoft.opacity(0.12)],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(height: 0.7)
        }
    }

    private func gameTitle(size: CGFloat, stacked: Bool) -> some View {
        VStack(alignment: .leading, spacing: min(16, size * 0.18)) {
            Text(stacked ? "贵阳\n捉鸡" : "贵阳捉鸡")
                .font(MahjongPalette.title(size)).tracking(size * 0.045)
                .lineSpacing(-size * 0.12)
                .foregroundColor(MahjongPalette.champagne)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("贵阳捉鸡").accessibilityAddTraits(.isHeader)
            HStack(spacing: 9) {
                Image(systemName: "person.3.fill").accessibilityHidden(true)
                Text("四人桌")
                Rectangle().fill(MahjongPalette.goldSoft.opacity(0.7)).frame(width: 1, height: 12)
                Text("万筒条 108 张")
            }
            .font(.system(size: stacked ? 13 : 14, weight: .medium))
            .foregroundColor(MahjongPalette.secondaryText)
            .accessibilityElement(children: .combine)
        }
    }

    private var enterButton: some View {
        Button(action: enter) {
            HStack {
                Text(canResume ? "继续对局" : "开始对局")
                    .font(.system(size: 17, weight: .semibold)).tracking(1)
                Spacer()
                Image(systemName: "arrow.right").font(.system(size: 16, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 21).frame(height: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(ClubEntryButton())
        .accessibilityIdentifier("home.enter")
    }

    private static let stillLife: CGImage? = {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        guard let url = bundle.url(forResource: "ClubStillLife", withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }()

    @ViewBuilder private var sculpture: some View {
        // Fixed-camera still of the club's jade screen, local chicken tiles and walnut stand.
        // The shadow is baked with the model so the lobby does not need a continuous render loop.
        if let image = Self.stillLife {
            Image(decorative: image, scale: 1)
                .resizable().interpolation(.high)
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }
}

private struct ClubEntryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return configuration.label
            .foregroundColor(Color(red: 0.113, green: 0.103, blue: 0.071))
            .background(shape.fill(LinearGradient(colors: [
                MahjongPalette.champagne, MahjongPalette.gold, Color(red: 0.79, green: 0.64, blue: 0.41)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)))
            .overlay(shape.strokeBorder(.white.opacity(0.45), lineWidth: 0.8))
            .background(shape.fill(Color(red: 0.39, green: 0.30, blue: 0.17))
                .offset(y: configuration.isPressed ? 1 : 2))
            .shadow(color: .black.opacity(0.32), radius: configuration.isPressed ? 1.5 : 4, y: 3)
            .brightness(configuration.isPressed ? -0.055 : 0)
    }
}

private struct ClubCrest: View {
    var body: some View {
        Canvas { canvas, size in
            var ink = canvas
            ink.scaleBy(x: size.width / 40, y: size.height / 40)
            var bezel = Path()
            bezel.addLines([CGPoint(x: 20, y: 1), CGPoint(x: 37, y: 9), CGPoint(x: 37, y: 28),
                            CGPoint(x: 20, y: 39), CGPoint(x: 3, y: 28), CGPoint(x: 3, y: 9)])
            bezel.closeSubpath()
            ink.fill(bezel, with: .linearGradient(Gradient(colors: [MahjongPalette.goldSoft, MahjongPalette.surface, MahjongPalette.background]),
                     startPoint: .zero, endPoint: CGPoint(x: 32, y: 39)))
            ink.stroke(bezel, with: .linearGradient(Gradient(colors: [MahjongPalette.champagne, MahjongPalette.goldSoft]),
                       startPoint: .zero, endPoint: CGPoint(x: 15, y: 39)), lineWidth: 1.2)
            var peaks = Path()
            peaks.addLines([CGPoint(x: 8, y: 26), CGPoint(x: 14, y: 17), CGPoint(x: 17, y: 21),
                            CGPoint(x: 23, y: 12), CGPoint(x: 32, y: 26)])
            peaks.move(to: CGPoint(x: 13, y: 27)); peaks.addLine(to: CGPoint(x: 17, y: 22))
            peaks.move(to: CGPoint(x: 20, y: 24)); peaks.addLine(to: CGPoint(x: 23, y: 19))
            ink.stroke(peaks, with: .color(MahjongPalette.champagne),
                       style: StrokeStyle(lineWidth: 1.65, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

private struct ClubRoomLight: View {
    var body: some View {
        Canvas { ink, size in
            let w = size.width, h = size.height
            let surface = Path(CGRect(origin: .zero, size: size))
            ink.fill(surface, with: .linearGradient(Gradient(colors: [
                Color(red: 0.047, green: 0.099, blue: 0.102),
                Color(red: 0.020, green: 0.052, blue: 0.057)
            ]), startPoint: .zero, endPoint: CGPoint(x: w * 0.15, y: h)))
            let focus = CGPoint(x: w * (w > h ? 0.68 : 0.53), y: h * (w > h ? 0.44 : 0.34))
            ink.fill(surface, with: .radialGradient(Gradient(colors: [
                Color(red: 0.115, green: 0.269, blue: 0.233), Color(red: 0.062, green: 0.15, blue: 0.135).opacity(0.6),
                .clear
            ]), center: focus, startRadius: 0, endRadius: min(w, h) * 0.85))
        }
        .accessibilityHidden(true)
    }
}
