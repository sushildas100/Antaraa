import SwiftUI

/// What Home's scroll ends on, once there is nothing more to load: a cassette
/// with its tape run out across the page. The reels turn while a song plays.
///
/// It is drawn on a board 720 units wide, scaled to the room it gets.
struct HomeEnding: View {
    @Environment(\.colorScheme) private var colorScheme

    private static let board = CGSize(width: 720, height: 760)
    private static let brand = [
        Color(red: 1, green: 0.624, blue: 0.110),
        Color(red: 1, green: 0.176, blue: 0.471),
        Color(red: 0.482, green: 0.184, blue: 0.969),
    ]

    private var dark: Bool { colorScheme == .dark }

    var body: some View {
        Color.clear
            .aspectRatio(Self.board.width / Self.board.height, contentMode: .fit)
            .frame(maxWidth: 440)
            .overlay {
                GeometryReader { geometry in
                    drawing(unit: geometry.size.width / Self.board.width)
                }
                // Drawn, not laid out: it reads the same in every language.
                .environment(\.layoutDirection, .leftToRight)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "Every song has its Antara. By Sushil Kumar Das"))
    }

    private func drawing(unit u: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            glow(Self.brand[0], 0.30, x: 160, y: 560, width: 600, height: 520, unit: u)
            glow(Self.brand[1], 0.42, x: 380, y: 540, width: 780, height: 620, unit: u)
            glow(Self.brand[2], 0.45, x: 610, y: 460, width: 660, height: 660, unit: u)

            words("Every song has", unit: u)
                .offset(x: 30 * u, y: 7 * u)
            HStack(spacing: 16 * u) {
                words("its Antara", unit: u)
                HeartShape()
                    .fill(LinearGradient(colors: Self.brand, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 60 * u, height: 54 * u)
                    .offset(y: 8 * u)
            }
            .offset(x: 30 * u, y: 105 * u)

            TapeRun().scale(u, anchor: .topLeading)
                .stroke(Color.black.opacity(0.22), lineWidth: 26 * u)
                .offset(y: 8 * u)
            TapeRun().scale(u, anchor: .topLeading)
                .stroke(Color(red: 0.227, green: 0.141, blue: 0.118), lineWidth: 22 * u)
            TapeRun().scale(u, anchor: .topLeading)
                .stroke(Color(red: 0.604, green: 0.416, blue: 0.333).opacity(0.8), lineWidth: 3 * u)
                .offset(y: -6 * u)

            cassette(unit: 0.92 * u)
                .rotationEffect(.degrees(5), anchor: UnitPoint(x: 320 / 640 / 0.92, y: 202 / 404 / 0.92))
                .offset(x: 66 * u, y: 286 * u)
        }
    }

    /// The cassette at `s` points to one unit of its own 640 x 404 drawing. The
    /// picture carries a margin round that, which holds its shadow.
    private func cassette(unit s: CGFloat) -> some View {
        CassetteReels()
            .frame(width: 640 * s, height: 404 * s)
            .background(alignment: .topLeading) {
                Image("cassette")
                    .renderingMode(.original)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 760 * s, height: 540 * s)
                    .offset(x: -60 * s, y: -40 * s)
            }
    }

    private func words(_ line: String, unit u: CGFloat) -> some View {
        let ink = dark ? Color.white : Color(red: 0.106, green: 0.063, blue: 0.188)
        let text = Text(verbatim: line)
            .font(.system(size: 98 * u, weight: .heavy))
            .tracking(-4 * u)
            .lineLimit(1)
            .fixedSize()
        // Cut out of the gradient rather than drawn in it: the letters are set
        // close enough to touch, and see-through ink would show double there.
        return text.hidden().overlay {
            LinearGradient(
                colors: [ink.opacity(dark ? 0.30 : 0.26), ink.opacity(dark ? 0.13 : 0.12)],
                startPoint: .top, endPoint: .bottom
            )
            .mask { text }
        }
    }

    private func glow(
        _ color: Color, _ strength: Double, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, unit u: CGFloat
    ) -> some View {
        EllipticalGradient(
            colors: [color.opacity(strength * (dark ? 0.85 : 0.5)), color.opacity(0)],
            center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5
        )
        .frame(width: width * u, height: height * u)
        .offset(x: (x - width / 2) * u, y: (y - height / 2) * u)
    }
}

/// The tape pulled out of the cassette, in the board's units: off to one side,
/// and a loop off to the other, past the edge of any window.
private struct TapeRun: Shape {
    func path(in _: CGRect) -> Path {
        var path = Path()
        func to(_ x: CGFloat, _ y: CGFloat, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) {
            path.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
        }
        path.move(to: CGPoint(x: 238, y: 642))
        to(-30, 660, 214, 726, 40, 720)
        to(-260, 604, -88, 610, -180, 604)
        path.addLine(to: CGPoint(x: -2400, y: 604))
        path.move(to: CGPoint(x: 444, y: 626))
        to(612, 680, 470, 730, 560, 756)
        to(560, 620, 664, 600, 560, 540)
        to(760, 620, 560, 680, 660, 700)
        to(980, 560, 820, 572, 900, 560)
        path.addLine(to: CGPoint(x: 3100, y: 560))
        return path
    }
}

private struct HeartShape: Shape {
    func path(in rect: CGRect) -> Path {
        // Drawn around an origin, 1.24 wide and from -0.55 to 0.62 down.
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.midX + x / 1.24 * rect.width, y: rect.minY + (y + 0.52) / 1.14 * rect.height)
        }
        var path = Path()
        path.move(to: point(0, -0.28))
        path.addCurve(to: point(-0.62, -0.16), control1: point(-0.12, -0.62), control2: point(-0.62, -0.62))
        path.addCurve(to: point(0, 0.62), control1: point(-0.62, 0.18), control2: point(-0.2, 0.42))
        path.addCurve(to: point(0.62, -0.16), control1: point(0.2, 0.42), control2: point(0.62, 0.18))
        path.addCurve(to: point(0, -0.28), control1: point(0.62, -0.62), control2: point(0.12, -0.62))
        path.closeSubpath()
        return path
    }
}
