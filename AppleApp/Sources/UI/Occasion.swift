import SwiftUI

/// The days the Antara mark dresses up for, in order of precedence: where two
/// overlap, the one listed first is worn.
///
/// Festivals that follow the moon have a date per year and are worn for a few
/// days around it, which also covers the day's difference there can be between
/// regions. The list runs to 2031; a year without a date is simply not
/// decorated. The Android app keeps the same list in Occasion.kt.
enum Occasion: String, CaseIterable {
    case diwali
    case holi
    case eid
    case rakshaBandhan = "raksha"
    case janmashtami
    case ganeshChaturthi = "ganesh"
    /// The nine nights, up to and including Dussehra.
    case navratri
    case newYear = "new-year"
    /// Makar Sankranti, Pongal and Lohri.
    case harvest
    case republicDay = "republic-day"
    case valentine
    case independenceDay = "independence-day"
    case halloween
    case christmas

    private enum Days {
        /// Month and day, both ends included; may run across the year's end.
        case fixed(from: (Int, Int), to: (Int, Int))
        /// A (year, month, day) for each year, and how long around it.
        case lunar([(Int, Int, Int)], before: Int = 0, after: Int = 0)
    }

    private var days: Days {
        switch self {
        case .diwali:
            .lunar([(2027, 10, 29), (2028, 10, 17), (2029, 11, 5), (2030, 10, 26), (2031, 11, 14)], before: 4, after: 2)
        case .holi:
            .lunar([(2027, 3, 22), (2028, 3, 11), (2029, 3, 1), (2030, 3, 20), (2031, 3, 9)], before: 2, after: 1)
        case .eid:
            .lunar([(2027, 3, 10), (2028, 2, 27), (2029, 2, 15), (2030, 2, 5), (2031, 1, 25)], before: 1, after: 1)
        case .rakshaBandhan:
            .lunar([(2027, 8, 17), (2028, 8, 5), (2029, 8, 23), (2030, 8, 13), (2031, 8, 2)], before: 1)
        case .janmashtami:
            .lunar([(2027, 8, 25), (2028, 8, 13), (2029, 9, 1), (2030, 8, 21), (2031, 8, 10)], before: 1)
        case .ganeshChaturthi:
            .lunar([(2027, 9, 4), (2028, 8, 23), (2029, 9, 11), (2030, 9, 1), (2031, 9, 20)], before: 1, after: 3)
        case .navratri:
            .lunar([(2027, 10, 9), (2028, 9, 27), (2029, 10, 16), (2030, 10, 6), (2031, 10, 25)], before: 9)
        case .newYear: .fixed(from: (12, 31), to: (1, 7))
        case .harvest: .fixed(from: (1, 13), to: (1, 15))
        case .republicDay: .fixed(from: (1, 24), to: (1, 26))
        case .valentine: .fixed(from: (2, 12), to: (2, 14))
        case .independenceDay: .fixed(from: (8, 13), to: (8, 15))
        case .halloween: .fixed(from: (10, 29), to: (10, 31))
        case .christmas: .fixed(from: (12, 1), to: (12, 30))
        }
    }

    /// What a tap on the mark sets falling. Christmas has snow.
    var confetti: [Color] {
        let hex: [UInt32] = switch self {
        case .diwali: [0xFFC928, 0xFF7A00, 0xFF2D78]
        case .holi: [0xFF2D8A, 0xFFC21F, 0x22C55E, 0x2F9BFF, 0x9B3DF5]
        case .eid: [0xFFD02E, 0x12846C, 0xFFF6D0]
        case .rakshaBandhan: [0xFF2D78, 0xFF8A1F, 0xFFC21F]
        case .janmashtami: [0x18B5C9, 0x2FAE5E, 0xFFC21F]
        case .ganeshChaturthi: [0xFF9A1F, 0xF4511E, 0xFFC53D]
        case .navratri: [0xFF2D78, 0xFFC21F, 0x22C1A4, 0x7B2FF7]
        case .newYear: [0xFF9F1C, 0xFF2D78, 0x7B2FF7, 0x45C8FF]
        case .harvest: [0xFF2D78, 0xFFC21F, 0x22C1A4, 0x45C8FF]
        case .republicDay, .independenceDay: [0xFF8A1F, 0xFFFFFF, 0x149A3C]
        case .valentine: [0xFF2D5F, 0xFF7BA8, 0xFF9CBD]
        case .halloween: [0xF57C14, 0x8B3DF0]
        case .christmas: [0xFFFFFF, 0xCFEAFF, 0x8FD0FF]
        }
        return hex.map {
            Color(
                red: Double($0 >> 16 & 0xFF) / 255,
                green: Double($0 >> 8 & 0xFF) / 255,
                blue: Double($0 & 0xFF) / 255
            )
        }
    }

    /// What the mark wears on `date`, if anything. Always by the Gregorian
    /// calendar, whichever one the device shows.
    static func on(_ date: Date) -> Occasion? {
        let calendar = Calendar(identifier: .gregorian)
        let today = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = today.year, let month = today.month, let day = today.day else { return nil }
        let start = calendar.startOfDay(for: date)
        return allCases.first { occasion in
            switch occasion.days {
            case .fixed(let from, let to):
                return from <= to
                    ? (month, day) >= from && (month, day) <= to
                    : (month, day) >= from || (month, day) <= to
            case .lunar(let dates, let before, let after):
                return dates.contains { festival in
                    guard festival.0 == year,
                          let on = calendar.date(from: DateComponents(year: festival.0, month: festival.1, day: festival.2)),
                          let offset = calendar.dateComponents([.day], from: calendar.startOfDay(for: on), to: start).day
                    else { return false }
                    return (-before...after).contains(offset)
                }
            }
        }
    }
}

/// Today's occasion, kept right for an app left open past midnight.
@MainActor @Observable
final class OccasionClock {
    static let shared = OccasionClock()
    private(set) var today = Occasion.on(Date())

    private init() {
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { OccasionClock.shared.today = Occasion.on(Date()) }
        }
    }
}

/// The art's canvas, drawn around the mark's own 730 x 484.
private enum FestiveCanvas {
    static let mark = CGSize(width: 730, height: 484)
    static let left: CGFloat = 110
    static let rise: CGFloat = 240
    static let size = CGSize(width: 950, height: 780)
}

extension View {
    /// Dresses the Antara mark, `height` tall at its own aspect, for
    /// `occasion`. The art overflows the mark without moving what is around it.
    func festive(_ occasion: Occasion?, markHeight height: CGFloat) -> some View {
        festive(occasion, unit: height / FestiveCanvas.mark.height, at: .zero)
    }

    /// The same for the app's tile, the mark on its gradient: the tile itself
    /// is dressed, along its top edge, as the art would be lost inside it.
    func festiveTile(_ occasion: Occasion?, side: CGFloat) -> some View {
        let unit = side * 0.933 / FestiveCanvas.mark.height
        return festive(occasion, unit: unit, at: CGPoint(x: side / 2 - 365 * unit, y: side * 0.057 - 10 * unit))
    }

    private func festive(_ occasion: Occasion?, unit: CGFloat, at origin: CGPoint) -> some View {
        overlay(alignment: .topLeading) {
            if let occasion {
                Image("festive-\(occasion.rawValue)")
                    .renderingMode(.original)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: FestiveCanvas.size.width * unit, height: FestiveCanvas.size.height * unit)
                    .offset(x: origin.x - FestiveCanvas.left * unit, y: origin.y - FestiveCanvas.rise * unit)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// The mark at the head of Home on the days it is dressed up; a tap on it sets
/// off confetti.
struct FestiveHomeMark: View {
    let occasion: Occasion
    let onTap: () -> Void

    private let height: CGFloat = 44

    var body: some View {
        Button {
            Haptics.play(.tap)
            onTap()
        } label: {
            Image(.bchLogo)
                .renderingMode(.template)
                .resizable()
                .foregroundStyle(Color.primary)
                .frame(width: height * FestiveCanvas.mark.width / FestiveCanvas.mark.height, height: height)
                .festive(occasion, markHeight: height)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.top, height * FestiveCanvas.rise / FestiveCanvas.mark.height)
        .accessibilityLabel(Text(verbatim: "Antara"))
    }
}

/// Slips of paper, or flakes at Christmas, falling over a page for a few
/// seconds each time `burst` changes. Touches pass through it, and it draws
/// nothing while it is not falling, or when Reduce Motion is on.
struct FestiveConfetti: View {
    let occasion: Occasion?
    let burst: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fall: Fall?

    private static let seconds = 7.0

    private struct Piece {
        let x = Double.random(in: 0...1)
        let delay = Double.random(in: 0...2)
        let width = Double.random(in: 5...10)
        let speed = Double.random(in: 110...300)
        let sway = Double.random(in: 6...24)
        let rate = Double.random(in: 1.6...4.4)
        let phase = Double.random(in: 0...(2 * .pi))
        let spin = Double.random(in: -2.4...2.4)
    }

    private struct Fall {
        let start = Date()
        let pieces = (0..<72).map { _ in Piece() }
    }

    var body: some View {
        ZStack {
            if let fall, let occasion {
                let colors = occasion.confetti
                let snow = occasion == .christmas
                TimelineView(.animation) { timeline in
                    Canvas { context, size in
                        let time = timeline.date.timeIntervalSince(fall.start)
                        context.opacity = min(1, max(0, (Self.seconds - time) / 1.4))
                        for (index, piece) in fall.pieces.enumerated() {
                            Self.draw(piece, color: colors[index % colors.count], snow: snow, at: time, in: size, context)
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: burst) {
            guard burst > 0, !reduceMotion else { return }
            fall = Fall()
            try? await Task.sleep(for: .seconds(Self.seconds))
            if !Task.isCancelled { fall = nil }
        }
    }

    private static func draw(
        _ piece: Piece, color: Color, snow: Bool, at time: Double, in size: CGSize, _ context: GraphicsContext
    ) {
        let local = time - piece.delay
        guard local > 0 else { return }
        let y = -20 + local * piece.speed * (snow ? 0.6 : 1)
        guard y < size.height + 20 else { return }
        let x = piece.x * size.width + sin(local * piece.rate + piece.phase) * piece.sway
        var slip = context
        slip.translateBy(x: x, y: y)
        if snow {
            let side = piece.width * 0.8
            slip.fill(Path(ellipseIn: CGRect(x: -side / 2, y: -side / 2, width: side, height: side)), with: .color(color))
        } else {
            slip.rotate(by: .radians(piece.phase + piece.spin * local))
            // Turning over in the air: its height foreshortens and comes back.
            let height = piece.width * 1.7 * (0.2 + 0.8 * abs(cos(local * piece.rate * 1.8 + piece.phase)))
            slip.fill(
                Path(CGRect(x: -piece.width / 2, y: -height / 2, width: piece.width, height: height)),
                with: .color(color)
            )
        }
    }
}
