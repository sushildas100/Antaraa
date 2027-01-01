import SwiftUI

/// The logo's own run of colour: saffron, through pink, to violet.
enum AntaraBrand {
    static let gradient = LinearGradient(
        colors: [
            Color(red: 1.0, green: 0.624, blue: 0.110),
            Color(red: 1.0, green: 0.176, blue: 0.471),
            Color(red: 0.482, green: 0.184, blue: 0.969),
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let developer = "Sushil Kumar Das"
}

/// The head of the About page: whose app this is, and which version.
struct AntaraAboutHeader: View {
    let version: String

    private var occasion: Occasion? { OccasionClock.shared.today }

    var body: some View {
        VStack(spacing: 6) {
            Image("bch-logo")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 58, height: 40)
                .foregroundStyle(.white)
                .frame(width: 84, height: 84)
                .background(AntaraBrand.gradient, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .festiveTile(occasion, side: 84)
                .padding(.top, occasion == nil ? 0 : 30)
                .accessibilityHidden(true)
                .padding(.bottom, 8)
            Text(verbatim: "Antara")
                .font(.title.weight(.bold))
            Text("Version \(version)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text("Developed by \(AntaraBrand.developer)")
                .font(.headline)
                .padding(.top, 4)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .accessibilityElement(children: .combine)
    }
}
