import SwiftUI

// Who is listening: the accounts as photos pegged on the cassette's tape, in
// the light of a window. The wall, its light and the name on it are one picture
// for each theme, made once, so that none of it is drawn here; and nothing
// moves but the photos, when there are more than fit. The Android app shows the
// same card, in AccountCard.kt.
//
// All sizes are in parts of the card's width, `PegLine.across` of them, so that
// the card is the same on a small phone and a Mac.

/// One account on the line.
struct AccountPhoto: Identifiable {
    let id: String
    let name: String
    var detail = ""
    var avatar: String?
    var selected = false
    let choose: () -> Void

    /// As many of its words as there is room for under the photo. The whole
    /// name is under the line.
    var shortName: String {
        let words = name.split(whereSeparator: \.isWhitespace)
        guard var short = words.first.map(String.init) else { return "" }
        for word in words.dropFirst() {
            if short.count + 1 + word.count > 13 { break }
            short += " " + word
        }
        return short
    }
}

/// Where photos of given widths hang, side by side. The few that fit are kept
/// in the middle of the card; more than that and the line runs on past its edge.
struct PegLine {
    static let across: CGFloat = 648
    static let edge: CGFloat = 40

    let widths: [CGFloat]
    let apart: CGFloat
    let length: CGFloat
    let start: CGFloat

    init(_ widths: [CGFloat]) {
        self.widths = widths
        let spaces = CGFloat(max(widths.count - 1, 0))
        let photos = widths.reduce(0, +)
        apart = spaces == 0 ? 0 : min(max((Self.across - 2 * Self.edge - photos) / spaces, 24), 34)
        let all = photos + spaces * apart
        length = max(all + 2 * Self.edge, Self.across)
        start = (length - all) / 2
    }

    func middle(_ index: Int) -> CGFloat {
        start + widths[..<index].reduce(0) { $0 + $1 + apart } + widths[index] / 2
    }
}

/// The card's wall, with the photos on their line.
struct AccountLine: View {
    /// Everyone there is, the one listening first; or while `managing`, every
    /// account that can be taken off.
    let photos: [AccountPhoto]
    let managing: Bool
    /// The card's width.
    let width: CGFloat
    let add: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private static let tall: CGFloat = 508
    private static let top: CGFloat = 68
    private static let sag: CGFloat = 50
    private static let tilts: [Double] = [-3, 3, -3.5, 2.5]

    static func panel(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.078, green: 0.078, blue: 0.098) : Color(red: 0.984, green: 0.984, blue: 0.992)
    }

    /// The colour along the top of the wall, for what the card is joined to there.
    static func wall(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.227, green: 0.184, blue: 0.165) : Color(red: 0.937, green: 0.886, blue: 0.816)
    }

    private var part: CGFloat { width / PegLine.across }

    private var line: PegLine {
        let alone = photos.count <= 1
        let widths = photos.indices.map { $0 > 0 ? 166 : alone ? 226 : 212 as CGFloat }
        return PegLine(managing ? widths : widths + [alone ? 146 : 134])
    }

    var body: some View {
        let line = line
        let panel = Self.panel(colorScheme)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: part * line.apart) {
                ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                    hang(PeggedPhoto(
                        photo: photo, managing: managing, shade: index, width: part * line.widths[index], part: part,
                        action: photo.choose
                    ), index, on: line)
                }
                if !managing {
                    hang(PeggedPhoto(
                        photo: nil, managing: false, shade: 0, width: part * line.widths[photos.count], part: part,
                        action: add
                    ), photos.count, on: line)
                }
            }
            .padding(.leading, part * line.start)
            .frame(width: part * line.length, height: part * Self.tall, alignment: .topLeading)
            .background(alignment: .topLeading) { string(line) }
        }
        .scrollDisabled(line.length <= PegLine.across)
        .frame(width: width, height: part * Self.tall)
        .background {
            Image("account-wall")
                .resizable()
                .accessibilityHidden(true)
                // The picture ends in the card's colour; this leaves no line where they meet.
                .overlay(alignment: .bottom) {
                    LinearGradient(colors: [panel.opacity(0), panel], startPoint: .top, endPoint: .bottom)
                        .frame(height: part * 60)
                }
        }
        .clipped()
    }

    private func hang(_ photo: PeggedPhoto, _ index: Int, on line: PegLine) -> some View {
        let low = Self.sag * HungString.hung(at: line.middle(index) / 2, across: line.length / 2)
        return photo
            .rotationEffect(.degrees(Self.tilts[index % Self.tilts.count]), anchor: .top)
            .padding(.top, part * (Self.top + low + 15))
    }

    /// Drawn at the size it is on a phone and scaled from there, to keep its
    /// thickness in step with the card. It is the same from either side.
    private func string(_ line: PegLine) -> some View {
        HungString(top: Self.top / 2, sag: Self.sag / 2)
            .frame(width: line.length / 2, height: Self.tall / 2)
            .scaleEffect(part * 2, anchor: .topLeading)
            .frame(width: part * line.length, height: part * Self.tall, alignment: .topLeading)
            .environment(\.layoutDirection, .leftToRight)
    }
}

/// A photo, or where there is none the empty one that adds an account.
private struct PeggedPhoto: View {
    let photo: AccountPhoto?
    let managing: Bool
    let shade: Int
    let width: CGFloat
    let part: CGFloat
    let action: () -> Void

    private static let paper = Color(red: 1, green: 0.965, blue: 0.890)
    private static let orange = Color(red: 1, green: 0.416, blue: 0.169)
    private static let stripes = [
        Color(red: 1, green: 0.647, blue: 0.122), orange,
        Color(red: 0.941, green: 0.208, blue: 0.478), Color(red: 0.478, green: 0.176, blue: 0.949),
    ]
    private static let shades = [
        [Color(red: 0.310, green: 0.525, blue: 0.776), Color(red: 0.122, green: 0.231, blue: 0.412)],
        [Color(red: 1, green: 0.624, blue: 0.290), Color(red: 0.827, green: 0.141, blue: 0.435)],
        [Color(red: 0.247, green: 0.710, blue: 0.608), Color(red: 0.051, green: 0.310, blue: 0.298)],
        [Color(red: 0.627, green: 0.420, blue: 1), Color(red: 0.227, green: 0.102, blue: 0.525)],
    ]

    private var edge: CGFloat { width * 0.06 }
    private var side: CGFloat { width - edge * 2 }
    private var chosen: Bool { photo?.selected == true && !managing }

    var body: some View {
        Button(action: action) {
            paper
                .overlay(alignment: .topLeading) { badge }
                .overlay(alignment: .top) { peg }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private var label: Text {
        guard let photo else { return Text("Add Account…") }
        return managing ? Text("Remove \(photo.name)") : Text(verbatim: photo.name)
    }

    private var paper: some View {
        VStack(spacing: 0) {
            picture
                .frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: part * 8))
                .padding(.top, edge)
            // Written on the photo, which does not grow with the text size. The
            // name is also under the line, which does.
            Group {
                if let photo { Text(verbatim: photo.shortName) } else { Text("Add") }
            }
            .font(.system(size: max(width * 0.115, part * 21), weight: .bold))
            .foregroundStyle(Color(red: 0.090, green: 0.090, blue: 0.106))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, edge)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if photo != nil {
                VStack(spacing: 0) { ForEach(0..<4, id: \.self) { Self.stripes[$0] } }
                    .frame(height: width * 0.11)
            }
        }
        .frame(width: width, height: width * 1.28)
        .background(Self.paper)
        .clipShape(RoundedRectangle(cornerRadius: part * 12))
        .shadow(color: .black.opacity(0.32), radius: part * 16, y: part * 10)
    }

    @ViewBuilder
    private var picture: some View {
        if let photo {
            LinearGradient(colors: Self.shades[shade % Self.shades.count], startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay {
                    // Under the picture, for while it loads and for when there is none.
                    Text(verbatim: photo.name.trimmingCharacters(in: .whitespaces).prefix(1).uppercased())
                        .font(.system(size: side * 0.5, weight: .bold))
                        .foregroundStyle(.white)
                }
                .overlay {
                    if let address = photo.avatar.flatMap(Self.sized) {
                        AsyncImage(url: address) { phase in
                            if case .success(let image) = phase { image.resizable().scaledToFill() }
                        }
                        .frame(width: side, height: side)
                    }
                }
        } else {
            LinearGradient(
                colors: [Color(red: 0.894, green: 0.867, blue: 0.816), Color(red: 0.812, green: 0.776, blue: 0.710)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .overlay {
                Image(systemName: "plus")
                    .font(.system(size: side * 0.3, weight: .medium))
                    .foregroundStyle(Color(red: 0.373, green: 0.349, blue: 0.302))
            }
        }
    }

    /// The avatar as large as it is shown here; its address asks for a small one.
    private static func sized(_ address: String) -> URL? {
        URL(string: address.replacingOccurrences(of: #"=s\d+"#, with: "=s400", options: .regularExpression))
    }

    @ViewBuilder
    private var badge: some View {
        if chosen || managing {
            let size = part * 46
            Image(systemName: managing ? "minus" : "checkmark")
                .font(.system(size: part * 21, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: size - part * 10, height: size - part * 10)
                .background(managing ? Color(red: 0.898, green: 0.216, blue: 0.173) : Self.orange, in: .circle)
                .padding(part * 5)
                .background(Self.paper, in: .circle)
                .padding(.leading, managing ? width - size * 0.7 : side - size * 0.72)
                .padding(.top, managing ? -size * 0.3 : side - size * 0.72)
        }
    }

    private var peg: some View {
        (chosen ? Self.orange : Color(red: 0.851, green: 0.659, blue: 0.376))
            .overlay(alignment: .leading) { Color.white.opacity(0.28).frame(width: part * 6) }
            .overlay(alignment: .top) { Color.black.opacity(0.30).frame(height: part * 3).padding(.top, part * 21) }
            .frame(width: part * 18, height: part * 50)
            .clipShape(RoundedRectangle(cornerRadius: part * 5))
            .offset(y: part * -30)
    }
}
