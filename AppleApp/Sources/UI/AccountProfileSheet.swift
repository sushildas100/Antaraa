import SwiftUI
#if os(iOS)
import UIKit
#endif
import AntaraShared

/// Who is listening, and the way to everything about accounts: the channels as
/// photos on a line to switch between, adding one, taking one off, Settings.
struct AccountProfileSheet: View {
    @Environment(AuthController.self) private var auth
    @Environment(AppModel.self) private var appModel
    @Environment(\.colorScheme) private var colorScheme
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #endif
    @Environment(\.dismiss) private var dismiss

    @State private var managing = false
    @State private var leaving: AccountSummary?
    @State private var confirming = false
    @State private var width: CGFloat = 344
    @State private var height: CGFloat = 460

    /// The account this sheet is showing, or nil for "whichever is selected".
    let scopedAccountId: String?

    init(scopedAccountId: String? = nil) {
        self.scopedAccountId = scopedAccountId
    }

    var body: some View {
        content
            .task(id: auth.listeningAs?.id) { await auth.refreshChannels() }
            .confirmationDialog(
                isListening(leaving) ? Text("Sign Out") : Text("Remove Account"),
                isPresented: $confirming,
                titleVisibility: .visible,
                presenting: leaving
            ) { account in
                if isListening(account) {
                    Button("Sign Out", role: .destructive) { leave { auth.signOut() } }
                } else {
                    Button("Remove", role: .destructive) { leave { auth.removeAccount(accountId: account.id) } }
                }
                Button("Cancel", role: .cancel) {}
            } message: { account in
                if isListening(account) {
                    Text("This also removes the sign-in from iCloud Keychain. Devices that already adopted it may remain signed in.")
                } else {
                    Text("\(account.displayName) is removed from this device only.")
                }
            }
    }

    #if os(macOS)
    private var content: some View {
        card.frame(width: width).fixedSize(horizontal: false, vertical: true)
            .background(AccountLine.panel(colorScheme), ignoresSafeAreaEdges: [])
            .presentationBackground(AccountLine.wall(colorScheme))
    }
    #else
    private var content: some View {
        ScrollView {
            card
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { if $0 > 0 { width = $0 } }
        // No wider than the narrowest iPhone has room for.
        .frame(idealWidth: 344, maxWidth: 380, idealHeight: height, maxHeight: height)
        .background(AccountLine.panel(colorScheme), ignoresSafeAreaEdges: [])
        .presentationCompactAdaptation(.popover)
        // Shows in the pointer to the button, which the card's wall runs up into.
        .presentationBackground(AccountLine.wall(colorScheme))
    }
    #endif

    private var card: some View {
        VStack(spacing: 0) {
            AccountLine(photos: managing ? logins : photos, managing: managing, width: width, add: addAccount)
            if auth.signedIn { identity } else { signedOutCard.padding(.horizontal, 20) }
            buttons
        }
    }

    // MARK: - Who there is

    private func isListening(_ account: AccountSummary?) -> Bool {
        account != nil && auth.listeningAs?.id == account?.id
    }

    /// Everyone there is to listen as, the one listening first.
    private var photos: [AccountPhoto] {
        guard auth.signedIn else { return [] }
        let all = auth.accounts.flatMap { account in
            account.profiles.map { profile in
                AccountPhoto(
                    id: account.id + "/" + profile.id, name: profile.name, detail: profile.handle, avatar: profile.avatar,
                    selected: isListening(account) && auth.listeningAs?.activeProfileId == profile.id
                ) {
                    auth.select(accountId: account.id, profileId: profile.id)
                    #if os(iOS)
                    Haptics.play(.tap)
                    #endif
                    dismiss()
                }
            }
        }
        // Signed in, but its channels are not known yet.
        guard let listening = all.first(where: \.selected) else {
            return [AccountPhoto(id: "listening", name: name, avatar: auth.accountPhotoUrl, selected: true) { dismiss() }] + all
        }
        return [listening] + all.filter { !$0.selected }
    }

    /// One photo for each login: signing out takes it with all its channels.
    private var logins: [AccountPhoto] {
        auth.accounts.map { account in
            let face = account.profiles.first { !$0.isBrandAccount } ?? account.profiles.first
            return AccountPhoto(id: account.id, name: account.displayName, avatar: face?.avatar) {
                leaving = account
                confirming = true
            }
        }
    }

    private var name: String {
        auth.listeningAs?.activeProfile?.name ?? auth.accountName ?? auth.listeningAs?.displayName
            ?? String(localized: "Signed In")
    }

    private func leave(_ action: () -> Void) {
        action()
        managing = false
        dismiss()
    }

    // MARK: - Under the line

    private var identity: some View {
        let detail = [auth.listeningAs?.activeProfile?.handle, auth.accountEmail].compactMap { $0 }.first { !$0.isEmpty }
        return VStack(spacing: 2) {
            Group {
                if managing { Text("Manage Accounts") } else { Text(verbatim: name) }
            }
            .font(.title2.weight(.bold))
            .lineLimit(1)
            Group {
                if managing { Text("Sign Out") } else { Text(verbatim: detail ?? " ") }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
        }
        .padding(.horizontal, 20)
        .accessibilityElement(children: .combine)
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            if managing {
                CardButton("Done") { managing = false }
            } else {
                if auth.signedIn, !auth.accounts.isEmpty {
                    CardButton("Manage", symbol: "person.2") { managing = true }
                }
                CardButton("Settings", symbol: "gearshape") {
                    dismiss()
                    #if os(macOS)
                    openSettings()
                    #else
                    appModel.settingsPresented = true
                    #endif
                }
                #if os(macOS)
                CardButton("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
                #endif
            }
        }
        .padding(14)
    }

    @ViewBuilder
    private var signedOutCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(.clear)
                    Circle()
                        .strokeBorder(Color.white.opacity(0.25), lineWidth: 0.75)
                    Image(systemName: "person.fill")
                        .scaledFont(size: 22, weight: .medium)
                        .foregroundStyle(.secondary)
                }
                .frame(width: 50, height: 50)
                .chromeGlass(in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    Text("Sign In to YouTube Music")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("Access your playlists, library, and personalized mixes.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Button {
                addAccount()
            } label: {
                HStack {
                    Spacer()
                    Text("Sign In")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                }
                .padding(.vertical, 10)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
    }

    private func addAccount() {
        dismiss()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            auth.loginPresented = true
        }
    }

}

private struct CardButton: View {
    let title: LocalizedStringKey
    let symbol: String?
    let action: () -> Void

    init(_ title: LocalizedStringKey, symbol: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
                Text(title).lineLimit(1).minimumScaleFactor(0.8)
            }
            .font(.callout.weight(.semibold))
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(.primary.opacity(0.07), in: .rect(cornerRadius: 15, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// The upstream account affordance at the right end of the top bar.
///
/// Designed as a pure 34pt glass circle (matching upstream `AVATAR_SIZE = 34.dp`)
/// with no outer rectangular bounding box, ensuring native iOS navigation bar
/// chrome treats the circle itself as the glass element.
struct TopBarAccountButton: View {
    @Environment(AuthController.self) private var auth
    @Environment(PlaybackController.self) private var controller
    @Environment(AppModel.self) private var appModel
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #endif
    @State private var showingProfiles = false

    var body: some View {
        Button {
            showingProfiles = true
        } label: {
            profileCircle
        }
        .buttonStyle(ProfileCircleButtonStyle())
        .accessibilityLabel(auth.signedIn ? "Account and Settings" : "Sign In and Settings")
        .contextMenu {
            if auth.signedIn {
                Button {
                    showingProfiles = true
                } label: {
                    Label("Account & Settings", systemImage: "person.crop.circle")
                }

                if let currentAccount = auth.listeningAs, currentAccount.profiles.count > 1 {
                    Menu {
                        ForEach(currentAccount.profiles) { profile in
                            Button {
                                auth.select(accountId: currentAccount.id, profileId: profile.id)
                            } label: {
                                if auth.listeningAs?.activeProfileId == profile.id {
                                    Label(profile.name, systemImage: "checkmark")
                                } else {
                                    Text(profile.name)
                                }
                            }
                        }
                    } label: {
                        Label("Switch Channel", systemImage: "arrow.triangle.2.circlepath")
                    }
                }

                Button {
                    auth.loginPresented = true
                } label: {
                    Label("Add Another Account", systemImage: "person.badge.plus")
                }

                Divider()

                Button(role: .destructive) {
                    auth.signOut()
                } label: {
                    Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.forward")
                }
            } else {
                Button {
                    auth.loginPresented = true
                } label: {
                    Label("Sign In", systemImage: "person.crop.circle.badge.plus")
                }

                Button {
                    #if os(macOS)
                    openSettings()
                    #else
                    appModel.settingsPresented = true
                    #endif
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
            }
        }
        .gesture(
            DragGesture(minimumDistance: 24)
                .onEnded { value in
                    guard auth.signedIn,
                          abs(value.translation.height) > abs(value.translation.width)
                    else { return }
                    auth.stepProfile(forward: value.translation.height > 0)
                }
        )
        // Joined to the button it opens from, on an iPhone too.
        .popover(isPresented: $showingProfiles) {
            AccountProfileSheet(scopedAccountId: auth.listeningAs?.id)
                .toastHost()
                .environment(controller)
                .environment(appModel)
                .environment(auth)
        }
    }

    @ViewBuilder
    private var profileCircle: some View {
        if auth.signedIn, let photoUrl = auth.accountPhotoUrl {
            Avatar(
                url: photoUrl,
                name: auth.accountName ?? String(localized: "Account"),
                side: 34
            )
            .clipShape(Circle())
            .overlay(
                Circle()
                    .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.6)
            )
            .contentShape(Circle())
            .shadow(color: .black.opacity(0.12), radius: 2, x: 0, y: 1)
        } else if auth.signedIn, let name = auth.accountName, !name.isEmpty {
            Avatar(
                url: nil,
                name: name,
                side: 34
            )
            .clipShape(Circle())
            .overlay(
                Circle()
                    .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.6)
            )
            .contentShape(Circle())
        } else {
            // Pure glass circle — "the glass thing itself"
            ZStack {
                Circle()
                    .fill(.clear)
                Circle()
                    .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.7)
                Image(systemName: "person.fill")
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(.primary.opacity(0.65))
            }
            .frame(width: 34, height: 34)
            .chromeGlass(in: Circle())
            .clipShape(Circle())
            .contentShape(Circle())
            .shadow(color: .black.opacity(0.08), radius: 2, x: 0, y: 1)
        }
    }
}

/// Custom button style for the top bar profile circle that prevents iOS toolbar
/// from wrapping the button in a rectangular or pill glass chrome, providing
/// smooth interactive spring feedback on press.
struct ProfileCircleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.90 : 1.0)
            .opacity(configuration.isPressed ? 0.82 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// An account's avatar, which opens the selector and steps between identities on
/// a swipe. The compact control upstream puts on every visible account avatar.
struct AccountAvatarButton: View {
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(AuthController.self) private var auth
    @Environment(PlaybackController.self) private var controller
    @Environment(AppModel.self) private var appModel
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #endif
    @State private var showingSheet = false

    private var profile: AccountProfile? { auth.listeningAs?.activeProfile }

    var body: some View {
        Button {
            showingSheet = true
        } label: {
            Avatar(url: profile?.avatar, name: profile?.name ?? String(localized: "Account"), side: 34)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "person.crop.circle.badge.checkmark")
                        .scaledFont(size: 11, weight: .semibold)
                        .foregroundStyle(.white, .black.opacity(0.55))
                        .offset(x: 2, y: 2)
                }
        }
        .buttonStyle(.plain)
        .disabled(!auth.signedIn || auth.listeningAs == nil)
        .opacity(auth.signedIn && auth.listeningAs != nil ? 1 : 0.4)
        .accessibilityLabel(auth.listeningAs.map { String(localized: "Listening as \($0.activeProfile?.name ?? $0.displayName)") } ?? String(localized: "Not signed in"))
        .accessibilityHint("Choose which YouTube channel to listen as")
        .popover(isPresented: $showingSheet) {
            AccountProfileSheet(scopedAccountId: auth.listeningAs?.id)
                .toastHost()
                .environment(controller)
                .environment(appModel)
                .environment(auth)
        }
        .gesture(
            DragGesture(minimumDistance: 24)
                .onEnded { value in
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    auth.stepProfile(forward: (value.translation.width < 0) != (layoutDirection == .rightToLeft))
                }
        )
    }
}

/// A round image that falls back to a monogram, on a chrome backing.
struct Avatar: View {
    let url: String?
    let name: String
    let side: CGFloat
    /// Where the avatar is mounted, which decides who draws the glass behind
    /// it. Defaults to the floating chrome every existing call site draws.
    var host: AvatarHost = .floating

    var body: some View {
        pane(
            ZStack {
                Circle()
                    .fill(.clear)

                Group {
                    if let url, let address = URL(string: url) {
                        AsyncImage(url: address) { phase in
                            if case .success(let image) = phase {
                                image
                                    .resizable()
                                    .scaledToFill()
                                    // Bounded at the image itself, not only by
                                    // the avatar's outer frame: a resizable
                                    // image inside AsyncImage takes whatever
                                    // its host proposes, and a toolbar item's
                                    // measurement pass can propose unbounded
                                    // space — which is how a loaded photo
                                    // rendered oversized and square in the Mac
                                    // titlebar.
                                    .frame(width: side, height: side)
                                    .clipShape(Circle())
                            } else {
                                monogram
                            }
                        }
                    } else {
                        monogram
                    }
                }
            }
            .frame(width: side, height: side)
        )
        .clipShape(Circle())
    }

    /// The glass behind the avatar, drawn by the avatar itself or left to the
    /// host toolbar per `AvatarHost`.
    @ViewBuilder
    private func pane<Content: View>(_ content: Content) -> some View {
        if host.drawsOwnPane(liquidGlassOS: Self.liquidGlassOS) {
            content.chromeGlass(in: Circle())
        } else {
            // The toolbar draws its own glass around the item on Liquid Glass
            // systems; a second lens inside it is what escaped the titlebar.
            content.toolbarChrome(in: Circle())
        }
    }

    /// Liquid Glass availability, read with `#available` and handed to the
    /// pure `AvatarHost` policy so the policy stays unit-testable.
    private static var liquidGlassOS: Bool {
        #if os(macOS)
        if #available(macOS 26.0, *) { return true } else { return false }
        #else
        if #available(iOS 26.0, *) { return true } else { return false }
        #endif
    }

    private var monogram: some View {
        Text(name.trimmingCharacters(in: .whitespaces).prefix(1).uppercased())
            .scaledFont(size: side * 0.42, weight: .semibold)
            .foregroundStyle(.white.opacity(0.95))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(monogramColor)
    }

    /// A deterministic color for the monogram fallback, derived from the name.
    ///
    /// Two channels with no avatar photo must still be tellable apart at a
    /// glance, and a flat translucent circle made them identical. The hue is
    /// hashed from the name so the same channel always gets the same color —
    /// across launches and across devices — without storing anything.
    private var monogramColor: Color {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return Color.accentColor.opacity(0.7) }
        var hash: UInt64 = 0
        for byte in trimmed.utf8 {
            hash = hash &* 31 &+ UInt64(byte)
        }
        let hue = Double(hash % 360) / 360.0
        return Color(hue: hue, saturation: 0.55, brightness: 0.75)
    }
}

#if os(iOS)
/// A page's leading top-bar items: the Antara mark and, on the iPad, back and
/// forward through the tab's pages, beside it as the Mac's titlebar has them.
struct TopBarLeadingItems: ToolbarContent {
    /// Off on a page that shows the mark itself.
    var showsMark = true
    @Environment(\.pageHistory) private var history

    var body: some ToolbarContent {
        if showsMark {
            ToolbarItem(placement: .topBarLeading) { TopBarLeadingMark() }
        }
        if let history {
            if #available(iOS 26.0, *) {
                ToolbarSpacer(.fixed, placement: .topBarLeading)
            }
            ToolbarItem(placement: .topBarLeading) { PageHistoryButtons(navigator: history) }
        }
    }
}

/// Back and forward through one tab's pages.
struct PageHistoryButtons: View {
    let navigator: PathNavigator

    var body: some View {
        HStack(spacing: 0) {
            button("chevron.backward", "Back", key: "[", enabled: navigator.canGoBack) { navigator.goBack() }
            button("chevron.forward", "Forward", key: "]", enabled: navigator.canGoForward) { navigator.goForward() }
        }
    }

    private func button(
        _ symbol: String, _ label: LocalizedStringKey, key: KeyEquivalent,
        enabled: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .scaledFont(size: 17, weight: .semibold)
                .frame(width: 36, height: 34)
                .contentShape(.rect)
        }
        .buttonStyle(ProfileCircleButtonStyle())
        .foregroundStyle(enabled ? Color.primary : Color.primary.opacity(0.3))
        .disabled(!enabled)
        .keyboardShortcut(key, modifiers: .command)
        .accessibilityLabel(label)
    }
}
#endif

/// Root-page brand mark: upstream FrostedTopBar's leading Antara logo,
/// sized and positioned for native Apple navigation bars across all primary tabs.
struct TopBarLeadingMark: View {
    private var occasion: Occasion? { OccasionClock.shared.today }

    var body: some View {
        Image(.bchLogo)
            .resizable()
            .scaledToFit()
            .frame(width: 28, height: 18)
            .festive(occasion, markHeight: 18)
            // The bar gives an item its own size and no more, so the art,
            // which overflows the mark, is given room here.
            .padding(.top, occasion == nil ? 0 : 9)
            .padding(.horizontal, occasion == nil ? 0 : 4)
            .accessibilityHidden(true)
    }
}
