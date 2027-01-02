import SwiftUI
@MainActor @Observable final class PlaybackController { var isPlaying = true }
@main struct PreviewApp: App {
    var body: some Scene { WindowGroup { if arg("card") != nil { CardPage() } else { Root() } } }
}
private func arg(_ name: String) -> String? { UserDefaults.standard.string(forKey: name) }

struct Root: View {
    @State private var controller = PlaybackController()
    @State private var position = ScrollPosition()
    @State private var scrolled = false
    private var fest: Bool { arg("fest") != nil }
    var body: some View {
        #if os(macOS)
        NavigationSplitView { List { Text("Home"); Text("Explore") } } detail: { page }
            .frame(minWidth: 1000, minHeight: 640).environment(controller)
            .preferredColorScheme(arg("look") == "dark" ? .dark : .light)
        #else
        page.environment(controller)
        #endif
    }
    private var head: some View {
        Group {
            if fest {
                Image(systemName: "waveform").resizable().frame(width: 66, height: 44).padding(.top, 22)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.top, 8)
            } else {
                #if os(macOS)
                Color.clear.frame(height: 64)
                #else
                Color.clear.frame(height: 0)
                #endif
            }
        }
        .frame(maxWidth: .infinity).background(alignment: .top) {
            #if os(macOS)
            HomeHeadString(line: 60).frame(height: 64)
            #else
            HomeHeadString(line: -52.5).frame(height: 1)
            #endif
        }
    }
    #if os(macOS)
    private let side: CGFloat = 176
    #else
    private var side: CGFloat { UIDevice.current.userInterfaceIdiom == .pad ? 186 : 160 }
    #endif
    private var page: some View {
        NavigationStack {
            ScrollView {
                head
                HStack(spacing: 8) { ForEach(["Romance", "Party", "Relax", "Workout"], id: \.self) { Text($0).font(.subheadline.weight(.medium)).padding(.horizontal, 16).frame(height: 36).background(.primary.opacity(0.1), in: .capsule) } }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.bottom, 14).padding(.top, 12)
                LazyVStack(alignment: .leading, spacing: 32) {
                    Row(title: "Top Picks for You", card: 212, height: 283, named: false); Row(title: "New releases", card: side, height: side, named: true); Row(title: "Music videos", card: side * 1.65, height: side * 0.93, named: true); Row(title: "Find Your Mood", card: side, height: side, named: true)
                }.padding(.horizontal, 24).padding(.vertical, 20)
            }
            .scrollPosition($position)
            .navigationTitle("Good evening, Sushil")
            .toolbar {
                #if os(iOS)
                if !fest { ToolbarItem(placement: .topBarLeading) { Image(systemName: "waveform").frame(width: 28, height: 18) } }
                ToolbarItem(placement: .topBarTrailing) { Button("x", systemImage: "slider.horizontal.3") {} }
                ToolbarItem(placement: .topBarTrailing) { Button("y", systemImage: "person.crop.circle") {} }
                #else
                ToolbarItem(placement: .primaryAction) { Button("x", systemImage: "slider.horizontal.3") {} }
                #endif
            }
        }
        .task {
            if let y = arg("scroll") { try? await Task.sleep(for: .seconds(1)); position.scrollTo(y: Double(y)!) }
        }
    }
}

struct Row: View {
    let title: String; let card: CGFloat; let height: CGFloat; let named: Bool
    private let names = ["Night Drive", "Monsoon Tape and Other Songs", "Golden Hour", "Blue Room", "Haldi"]
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title2.weight(.bold))
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(0..<10) { i in
                        VStack(alignment: .leading, spacing: 8) {
                            RoundedRectangle(cornerRadius: 10).fill(LinearGradient(colors: [[.orange, .purple], [.teal, .blue], [.red, .orange], [.indigo, .pink]][i % 4], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: card, height: height).shadow(color: .black.opacity(0.15), radius: 5, y: 2)
                            if named {
                                Text(names[i % 5]).font(.callout.weight(.medium)).lineLimit(1)
                                Text("Album").font(.footnote).foregroundStyle(.secondary)
                            }
                        }.frame(width: card, alignment: .leading)
                    }
                }.padding(.vertical, 2)
            }
            .contentMargins(.horizontal, 24, for: .scrollContent)
            .padding(.horizontal, -24)
        }
    }
}

struct CardPage: View {
    @State private var width: CGFloat = 344
    @State private var height: CGFloat = 460
    @State private var shown = false
    @Environment(\.colorScheme) private var scheme
    private func person(_ n: String, _ on: Bool = false) -> AccountPhoto { AccountPhoto(id: n, name: n, selected: on) {} }
    private var people: [AccountPhoto] { Array([person("Sushil Kumar Das", true), person("Antara Music"), person("Meera"), person("Ravi")].prefix(Int(arg("card")!) ?? 1)) }
    private var card: some View {
        VStack(spacing: 0) {
            AccountLine(photos: people, managing: arg("manage") != nil, width: width, add: {})
            Text("Sushil Kumar Das").font(.title2.weight(.bold)); Text("@sushilkumardas5664").font(.subheadline).foregroundStyle(.secondary)
            HStack { ForEach(["Manage", "Settings"], id: \.self) { Text($0).frame(maxWidth: .infinity, minHeight: 48).background(.primary.opacity(0.07), in: .rect(cornerRadius: 15)) } }.padding(14)
        }
    }
    private var button: some View {
        Button { shown = true } label: { Text("S").font(.headline).foregroundStyle(.white).frame(width: 34, height: 34).background(.blue, in: .circle) }
            .buttonStyle(.plain)
            .popover(isPresented: $shown, arrowEdge: arrow) { content }
    }
    #if os(macOS)
    private let arrow = Edge.bottom
    private var content: some View {
        card.frame(width: width).fixedSize(horizontal: false, vertical: true)
            .background(AccountLine.panel(scheme), ignoresSafeAreaEdges: []).presentationBackground(AccountLine.wall(scheme))
    }
    #else
    private let arrow = Edge.top
    private var content: some View {
        ScrollView { card.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 } }
            .scrollBounceBehavior(.basedOnSize)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { if $0 > 0 { width = $0 } }
            .frame(idealWidth: 344, maxWidth: 380, idealHeight: height, maxHeight: height)
            .background(AccountLine.panel(scheme), ignoresSafeAreaEdges: [])
            .presentationCompactAdaptation(.popover)
            .presentationBackground(AccountLine.wall(scheme))
    }
    #endif
    var body: some View {
        NavigationStack {
            ScrollView { LinearGradient(colors: [.orange, .purple], startPoint: .top, endPoint: .bottom).frame(height: 900).padding() }
                .navigationTitle("Good evening")
                .toolbar { ToolbarItem(placement: .primaryAction) { button } }
        }
        #if os(macOS)
        .frame(minWidth: 900, minHeight: 600).preferredColorScheme(arg("look") == "dark" ? .dark : .light)
        #endif
        .task { try? await Task.sleep(for: .seconds(1)); shown = true }
    }
}
