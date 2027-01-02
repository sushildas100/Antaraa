import SwiftUI

// The cassette's tape, run up the whole of Home. One length of it makes a loop
// across the head of the page; its two ends come down the two sides, slipping
// behind each row of cards and out again under it, to the two ends that
// `HomeEnding`'s cassette has pulled out of it. The Android app draws the same
// strings, in HomeStrings.kt.
//
// Nothing here moves. A row's strings belong to that row and are laid out once
// for its size, so scrolling costs no more than it would without them. Rows
// need not know of each other: every string leaves by the side it came from.

extension EnvironmentValues {
    /// Whether the rows here have Home's strings behind them.
    @Entry var homeStrings = false
}

/// Where a row's two strings come down between its cards, from the leading edge.
struct StringGaps: Equatable {
    var leading: CGFloat?
    var trailing: CGFloat?

    /// The gaps in a row `width` wide of cards `card` wide and `gap` apart: the
    /// first, and the last that is clear of the far edge. With a single gap on
    /// the page, it is the string's whose side it is on, and the other stays
    /// behind the cards.
    init(width: CGFloat, gutter: CGFloat, card: CGFloat, gap: CGFloat) {
        let first = gutter + card + gap / 2
        let edge = width - gap - 2
        guard card > 0, first <= edge else { return }
        let last = first + ((edge - first) / (card + gap)).rounded(.down) * (card + gap)
        if last > first {
            (leading, trailing) = (first, last)
        } else if first > width * 0.6 {
            trailing = first
        } else {
            leading = first
        }
    }
}

/// The cards a row's strings pass behind.
struct StringRow: Equatable {
    /// How wide each card is, and the space between two.
    var card: CGFloat
    var gap: CGFloat
    /// How tall the cards' pictures are, where there are names under them. The
    /// strings then come down between the names rather than behind them. Nil
    /// for cards that fill the row's height.
    var art: CGFloat?
    /// The side padding of the page, which the row reaches out of.
    var gutter: CGFloat = 24
    /// The room the row leaves over and under its cards.
    var margin: CGFloat = 2
}

extension View {
    /// Draws Home's two strings behind a row of cards. Does nothing off Home.
    func homeStrings(behind row: StringRow) -> some View {
        modifier(RowStrings(row: row))
    }

    /// Keeps a name readable where a string passes behind it as its row is swiped.
    func overHomeStrings() -> some View {
        modifier(OverStrings())
    }
}

private struct RowStrings: ViewModifier {
    let row: StringRow
    @Environment(\.homeStrings) private var shown

    func body(content: Content) -> some View {
        content.background {
            if shown {
                StringsView(shadeEnd: { height in row.art.map { row.margin + $0 } ?? height - row.margin }) { size in
                    StringRun.row(row, in: size)
                }
                .padding(.horizontal, -row.gutter)
            }
        }
    }
}

private struct OverStrings: ViewModifier {
    @Environment(\.homeStrings) private var shown
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.background {
            #if os(iOS)
            if shown { RoundedRectangle(cornerRadius: 5).fill(Color(uiColor: .systemBackground)) }
            #else
            // A dark window takes a tint from the desktop that a fill would
            // not match, and light letters are clear enough over a string.
            if shown, colorScheme == .light {
                RoundedRectangle(cornerRadius: 5).fill(Color(nsColor: .windowBackgroundColor))
            }
            #endif
        }
    }
}

/// The loop across the head of Home. It lies `line` down from the top of where
/// it is put, and rises some 55 points over that.
struct HomeHeadString: View {
    let line: CGFloat

    var body: some View {
        StringsView { size in [StringRun.head(width: size.width, line: line)] }
    }
}

/// One length of the tape hung from side to side, its ends `top` down and its
/// bend `sag` under them. `hung(at:across:)` tells how low it hangs.
struct HungString: View {
    let top: CGFloat
    let sag: CGFloat

    var body: some View {
        StringsView { size in [StringRun.hung(width: size.width, top: top, sag: sag)] }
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

    static func row(_ row: StringRow, in size: CGSize) -> [StringRun] {
        let width = size.width
        let top = row.margin
        let height = size.height - 2 * row.margin
        let enter = top + 21
        let gaps = StringGaps(width: width, gutter: row.gutter, card: row.card, gap: row.gap)

        guard let art = row.art else {
            // Nothing to keep clear of under the cards: each string swings in
            // behind them and back out.
            let leave = top + height + 14
            var leading = StringRun(-out, enter, lit: -1)
            leading.to(30, enter, 125, top + height * 0.20, 125, top + height * 0.49)
            leading.to(125, top + height * 0.84, 125, leave, -out, leave)
            let turn = max((gaps.trailing ?? gaps.leading ?? width * 0.65) - 110, 60)
            var trailing = StringRun(width + out, enter, lit: 1)
            trailing.to(width - 40, enter, turn, top + height * 0.20, turn, top + height * 0.49)
            trailing.to(turn, top + height * 0.84, width - 100, leave, width + out, leave)
            return [leading, trailing]
        }

        let leave = top + height + 16
        let names = top + height - 4
        let straight = top + art + (names - top - art) * 0.45
        // Down through the gap as far as the names go, then round and out.
        func finish(_ run: inout StringRun, at x: CGFloat, side: CGFloat) {
            let end = side < 0 ? -out : width + out
            let turned = x + side * 26
            run.to(x, straight + 4, x, names - 4, x, names)
            run.to(x, names + 10, x + side * 10, leave, turned, leave)
            run.to(
                turned + (end - turned) * 0.35, leave, turned + (end - turned) * 0.7, leave + 8, end, leave + 4
            )
        }
        var runs: [StringRun] = []
        var leading = StringRun(-out, enter, lit: -1)
        if let x = gaps.leading {
            leading.to(x * 0.5, enter, x, top + art * 0.35, x, straight)
            finish(&leading, at: x, side: -1)
        } else {
            // In behind the first card, and out again the way it came.
            leading.to(80, enter, 80, top + art * 0.86, -out, top + art * 0.86)
        }
        runs.append(leading)
        if let x = gaps.trailing {
            // Round behind the card before the gap, and back to it.
            let turn = max(x - (row.card + row.gap) * 0.68, 40)
            var trailing = StringRun(width + out, enter, lit: 1)
            trailing.to(width - 20, enter, turn, top + art * 0.10, turn, top + art * 0.42)
            trailing.to(turn, top + art * 0.78, x, top + art * 0.66, x, straight)
            finish(&trailing, at: x, side: 1)
            runs.append(trailing)
        }
        return runs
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

private struct StringsView: View {
    /// The line the cards end on, for the view's height: the strings are in
    /// their shade down to it.
    var shadeEnd: ((CGFloat) -> CGFloat)?
    let runs: (CGSize) -> [StringRun]

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        GeometryReader { geometry in
            let height = max(geometry.size.height, 1)
            let foot = shadeEnd?(height) ?? 0
            let runs = runs(geometry.size)
            ZStack {
                ForEach(runs.indices, id: \.self) { index in
                    string(runs[index], tape: tape(shadedTo: foot / height, over: 11 / height))
                }
            }
        }
        // The mark and the photo change sides in these languages, and so do the
        // strings. They are mirrored once, here, rather than by each shape.
        .environment(\.layoutDirection, .leftToRight)
        .scaleEffect(x: layoutDirection == .rightToLeft ? -1 : 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var dark: Bool { colorScheme == .dark }

    private func string(_ run: StringRun, tape: LinearGradient) -> some View {
        let wide = StrokeStyle(lineWidth: StringRun.width, lineJoin: .round)
        let thin = StrokeStyle(lineWidth: 1.2, lineJoin: .round)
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

    /// The tape's brown, darker down to `foot` of the height and back to itself just after.
    private func tape(shadedTo foot: CGFloat, over reach: CGFloat) -> LinearGradient {
        let brown: (Double, Double, Double) = dark ? (0.333, 0.208, 0.169) : (0.353, 0.220, 0.173)
        let shade = shadeEnd == nil ? 1 : 0.62
        return LinearGradient(
            colors: [
                Color(red: brown.0 * shade, green: brown.1 * shade, blue: brown.2 * shade),
                Color(red: brown.0, green: brown.1, blue: brown.2),
            ],
            startPoint: UnitPoint(x: 0.5, y: foot),
            endPoint: UnitPoint(x: 0.5, y: foot + reach)
        )
    }
}
