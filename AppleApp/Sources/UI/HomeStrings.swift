import SwiftUI

// Lengths of the cassette's tape: the loop across the head of Home, which ends
// on `HomeEnding`'s cassette with more of it, and the line the account card's
// photos hang on. Nothing here moves. The Android app draws the same, in
// HomeStrings.kt.

/// The loop across the head of Home. It lies `line` down from the top of where
/// it is put, and rises some 55 points over that.
struct HomeHeadString: View {
    let line: CGFloat

    var body: some View {
        StringView { StringRun.head(width: $0, line: line) }
    }
}

/// One length of the tape hung from side to side, its ends `top` down and its
/// bend `sag` under them. `hung(at:across:)` tells how low it hangs.
struct HungString: View {
    let top: CGFloat
    let sag: CGFloat

    var body: some View {
        StringView { StringRun.hung(width: $0, top: top, sag: sag) }
    }

    /// How far under its ends the string is at `x`, for each 1 of its sag.
    static func hung(at x: CGFloat, across width: CGFloat) -> CGFloat {
        var (from, to): (CGFloat, CGFloat) = (0, 1)
        for _ in 0..<16 {
            let t = (from + to) / 2, s = 1 - t
            let bends = 3 * s * s * t * width * StringRun.hangs + 3 * s * t * t * width * (1 - StringRun.hangs)
            if t * t * t * (width + StringRun.out) - s * s * s * StringRun.out + bends < x { from = t } else { to = t }
        }
        return 3 * from * (1 - from)
    }
}

// MARK: - Where they run

/// One string: cubic curves end to end.
private struct StringRun {
    struct Curve {
        var start, control1, control2, end: CGPoint

        func point(at t: CGFloat, aside: CGFloat) -> CGPoint {
            let s = 1 - t
            func place(_ axis: KeyPath<CGPoint, CGFloat>) -> CGFloat {
                s * s * s * start[keyPath: axis] + 3 * s * s * t * control1[keyPath: axis]
                    + 3 * s * t * t * control2[keyPath: axis] + t * t * t * end[keyPath: axis]
            }
            func slope(_ axis: KeyPath<CGPoint, CGFloat>) -> CGFloat {
                s * s * (control1[keyPath: axis] - start[keyPath: axis])
                    + 2 * s * t * (control2[keyPath: axis] - control1[keyPath: axis])
                    + t * t * (end[keyPath: axis] - control2[keyPath: axis])
            }
            let (dx, dy) = (slope(\.x), slope(\.y))
            let long = max(hypot(dx, dy), 0.001)
            return CGPoint(x: place(\.x) + dy / long * aside, y: place(\.y) - dx / long * aside)
        }
    }

    static let width: CGFloat = 8.5
    /// How far past the page's edges a string goes on.
    static let out: CGFloat = 24
    /// Where along its width a hung string bends, from either end.
    static let hangs: CGFloat = 0.22

    private(set) var curves: [Curve] = []
    private var end: CGPoint
    /// The side its light is on as it runs: 1 for the left of its way, -1 for the right.
    let lit: CGFloat
    /// The curve that crosses over the rest, and where along it.
    var over: (curve: Int, at: CGFloat)?

    init(_ x: CGFloat, _ y: CGFloat, lit: CGFloat) {
        end = CGPoint(x: x, y: y)
        self.lit = lit
    }

    mutating func to(
        _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ x: CGFloat, _ y: CGFloat
    ) {
        let next = CGPoint(x: x, y: y)
        curves.append(Curve(start: end, control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2), end: next))
        end = next
    }

    var line: Path {
        Path { path in
            guard let first = curves.first else { return }
            path.move(to: first.start)
            for curve in curves { path.addCurve(to: curve.end, control1: curve.control1, control2: curve.control2) }
        }
    }

    /// The light along the string, which runs beside its middle.
    var light: Path {
        Path { path in
            path.addLines(curves.flatMap { curve in
                (0...20).map { curve.point(at: CGFloat($0) / 20, aside: Self.width * 0.27 * lit) }
            })
        }
    }

    /// What lies on top at the crossing, out to `reach` either way along its curve.
    func crossing(reach: CGFloat, light: Bool = false) -> Path {
        Path { path in
            guard let over else { return }
            path.addLines((0...20).map {
                curves[over.curve].point(
                    at: over.at - reach + 2 * reach * CGFloat($0) / 20, aside: light ? Self.width * 0.27 * lit : 0
                )
            })
        }
    }

    static func hung(width: CGFloat, top: CGFloat, sag: CGFloat) -> StringRun {
        var run = StringRun(-out, top, lit: 1)
        run.to(width * hangs, top + sag, width * (1 - hangs), top + sag, width + out, top)
        return run
    }

    /// Straight across under the page's buttons, but for one loop that stands
    /// up between them.
    static func head(width: CGFloat, line y: CGFloat) -> StringRun {
        let x = width * 0.42
        var run = StringRun(-out, y - 1, lit: 1)
        run.to(x * 0.35, y - 6, x - 70, y + 3, x - 25, y)
        run.to(x + 14, y - 2, x + 28, y - 55, x, y - 55)
        run.to(x - 27, y - 55, x - 22, y + 1, x + 30, y + 2)
        run.to(x + (width - x) * 0.45, y + 3, x + (width - x) * 0.75, y - 5, width + out, y)
        run.over = (2, 0.73)
        return run
    }
}

// MARK: - Drawing them

private struct StringView: View {
    /// The string, for the width there is.
    let run: (CGFloat) -> StringRun

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        GeometryReader { string(run($0.size.width)) }
            // The mark and the photo change sides in these languages, and so does
            // the string. It is mirrored once, here, rather than by each shape.
            .environment(\.layoutDirection, .leftToRight)
            .scaleEffect(x: layoutDirection == .rightToLeft ? -1 : 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func string(_ run: StringRun) -> some View {
        let dark = colorScheme == .dark
        let wide = StrokeStyle(lineWidth: StringRun.width, lineJoin: .round)
        let thin = StrokeStyle(lineWidth: 1.2, lineJoin: .round)
        let tape = dark ? Color(red: 0.333, green: 0.208, blue: 0.169) : Color(red: 0.353, green: 0.220, blue: 0.173)
        let light = dark ? Color(red: 0.753, green: 0.541, blue: 0.427) : Color(red: 0.769, green: 0.569, blue: 0.478)
        return ZStack {
            run.line
                .stroke(.black.opacity(dark ? 0.30 : 0.10), lineWidth: StringRun.width + 1)
                .offset(y: 2.5)
            run.line.stroke(tape, style: wide)
            run.light.stroke(light, style: thin)
            if run.over != nil {
                run.crossing(reach: 0.05)
                    .stroke(Color(red: 0.17, green: 0.105, blue: 0.085), lineWidth: StringRun.width + 3)
                run.crossing(reach: 0.09).stroke(tape, style: wide)
                run.crossing(reach: 0.09, light: true).stroke(light, style: thin)
            }
        }
    }
}
