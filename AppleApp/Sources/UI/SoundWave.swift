import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif
import AntaraShared

/// The brand's five stripes, warm to cool: the wave's run of colour, and the
/// cassette's label.
enum BrandStripes {
    private static let stops: [(Double, Double, Double)] = [
        (255, 159, 28), (255, 106, 61), (255, 45, 120), (181, 47, 192), (123, 47, 247),
    ]

    /// The stripes as one continuous run, at `t` from 0 to 1.
    static func color(at t: Double) -> CGColor {
        let place = min(max(t, 0), 1) * Double(stops.count - 1)
        let index = min(Int(place), stops.count - 2)
        let part = place - Double(index)
        let (a, b) = (stops[index], stops[index + 1])
        func mix(_ x: Double, _ y: Double) -> CGFloat { CGFloat((x + (y - x) * part) / 255) }
        return CGColor(red: mix(a.0, b.0), green: mix(a.1, b.1), blue: mix(a.2, b.2), alpha: 1)
    }
}

/// The logo's own little sound wave, carried on across the top of Home. It
/// dances while a song plays and settles into a low line when none does.
struct SoundWave: View {
    @Environment(PlaybackController.self) private var controller
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        SoundWaveLayers(
            playing: controller.isPlaying,
            still: reduceMotion,
            mirrored: layoutDirection == .rightToLeft
        )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#if os(iOS)
private typealias LayersRepresentable = UIViewRepresentable
private typealias LayersBase = UIView
#else
private typealias LayersRepresentable = NSViewRepresentable
private typealias LayersBase = NSView
#endif

private struct SoundWaveLayers: LayersRepresentable {
    let playing: Bool
    let still: Bool
    let mirrored: Bool

    #if os(iOS)
    func makeUIView(context: Context) -> SoundWaveView { SoundWaveView(frame: .zero) }
    func updateUIView(_ view: SoundWaveView, context: Context) {
        view.configure(playing: playing, still: still, mirrored: mirrored)
    }
    #else
    func makeNSView(context: Context) -> SoundWaveView { SoundWaveView(frame: .zero) }
    func updateNSView(_ view: SoundWaveView, context: Context) {
        view.configure(playing: playing, still: still, mirrored: mirrored)
    }
    #endif
}

/// A view whose layers are moved by Core Animation, for the reason
/// `PlayingBars` gives: the render server runs the motion, and the app does no
/// work per frame. `place` lays the layers out, `animate` starts or stops them.
private class MovingLayersView: LayersBase {
    #if os(iOS)
    private var foregroundObserver: NSObjectProtocol?
    final var host: CALayer { layer }
    #else
    final var host: CALayer { layer! }
    #endif

    override init(frame: CGRect) {
        super.init(frame: frame)
        #if os(iOS)
        isUserInteractionEnabled = false
        // iOS strips layer animations when the app is backgrounded.
        foregroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.animate() }
        }
        #else
        wantsLayer = true
        #endif
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        #if os(iOS)
        if let foregroundObserver { NotificationCenter.default.removeObserver(foregroundObserver) }
        #endif
    }

    func place() {}
    func animate() {}

    final func withoutActions(_ body: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body()
        CATransaction.commit()
    }

    #if os(iOS)
    override func layoutSubviews() {
        super.layoutSubviews()
        place()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        animate()
    }
    #else
    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        place()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        animate()
    }
    #endif
}

private final class SoundWaveView: MovingLayersView {
    /// A bar's width, and from one bar to the next.
    private static let bar: CGFloat = 4.5
    private static let step: CGFloat = 8.25
    private static let low: CGFloat = 6
    /// How much of its full height the wave keeps while nothing plays.
    private static let resting: CGFloat = 0.16
    /// One round of the dance, which ends where it began.
    private static let round: CFTimeInterval = 5
    private static let frames = 60
    private static let settle: CFTimeInterval = 0.5

    private var bars: [CALayer] = []
    private var placedSize = CGSize.zero
    private var playing = false
    private var still = false
    private var mirrored = false

    func configure(playing: Bool, still: Bool, mirrored: Bool) {
        guard playing != self.playing || still != self.still || mirrored != self.mirrored else { return }
        let turned = mirrored != self.mirrored
        self.playing = playing
        self.still = still
        self.mirrored = mirrored
        if turned { placedSize = .zero; place() } else { animate() }
    }

    /// How tall a bar stands, 0 to 1, at `time` from 0 to 1 through the round:
    /// nothing at either end, fullest in the middle, each bar on its own beat.
    private static func level(_ index: Int, of count: Int, at time: Double) -> CGFloat {
        guard count > 1 else { return 0 }
        let i = Double(index)
        let swell = max(0, sin(.pi * i / Double(count - 1)))
        let drift = 0.9 * sin(i * 0.7 + 2 * .pi * time) - 0.9 * sin(i * 0.7)
        return CGFloat(swell * (0.3 + 0.7 * abs(sin(i * 1.15 + 0.4 + 4 * .pi * time + drift))))
    }

    private func height(_ index: Int, at time: Double, swell: CGFloat) -> CGFloat {
        Self.low + max(0, bounds.height - Self.low) * swell * Self.level(index, of: bars.count, at: time)
    }

    override func place() {
        guard bounds.size != placedSize else { return }
        placedSize = bounds.size
        let span = bounds.width - Self.bar
        // Too few bars would not read as a wave.
        let count = span < 48 ? 0 : Int(span / Self.step) + 1
        withoutActions {
            while bars.count > count { bars.removeLast().removeFromSuperlayer() }
            while bars.count < count {
                let layer = CALayer()
                layer.cornerRadius = Self.bar / 2
                host.addSublayer(layer)
                bars.append(layer)
            }
            for (index, layer) in bars.enumerated() {
                let part = CGFloat(index) / CGFloat(max(count - 1, 1))
                let x = Self.bar / 2 + span * (mirrored ? 1 - part : part)
                layer.backgroundColor = BrandStripes.color(at: Double(part))
                layer.position = CGPoint(x: x, y: bounds.height / 2)
            }
        }
        animate()
    }

    override func animate() {
        let moving = playing && !still && window != nil
        withoutActions {
            for (index, layer) in bars.enumerated() {
                let before = layer.presentation()?.bounds.height ?? layer.bounds.height
                let after = height(index, at: 0, swell: playing ? 1 : Self.resting)
                layer.removeAllAnimations()
                layer.bounds = CGRect(x: 0, y: 0, width: Self.bar, height: after)
                guard !still, window != nil else { continue }
                // From wherever the bar stands to where it is going, then on.
                let settle = CABasicAnimation(keyPath: "bounds.size.height")
                settle.fromValue = before
                settle.toValue = after
                settle.duration = Self.settle
                settle.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                layer.add(settle, forKey: "settle")
                guard moving else { continue }
                let dance = CAKeyframeAnimation(keyPath: "bounds.size.height")
                dance.values = (0...Self.frames).map { height(index, at: Double($0) / Double(Self.frames), swell: 1) }
                dance.duration = Self.round
                dance.repeatCount = .infinity
                dance.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + Self.settle
                dance.isRemovedOnCompletion = false
                layer.add(dance, forKey: "dance")
            }
        }
    }
}

// MARK: - The cassette's reels

/// The two hubs in the cassette's window, on its own 640 x 404 drawing. They
/// turn while a song plays.
struct CassetteReels: View {
    @Environment(PlaybackController.self) private var controller
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        CassetteReelsLayers(turning: controller.isPlaying && !reduceMotion)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct CassetteReelsLayers: LayersRepresentable {
    let turning: Bool

    #if os(iOS)
    func makeUIView(context: Context) -> CassetteReelsView { CassetteReelsView(frame: .zero) }
    func updateUIView(_ view: CassetteReelsView, context: Context) { view.configure(turning: turning) }
    #else
    func makeNSView(context: Context) -> CassetteReelsView { CassetteReelsView(frame: .zero) }
    func updateNSView(_ view: CassetteReelsView, context: Context) { view.configure(turning: turning) }
    #endif
}

private final class CassetteReelsView: MovingLayersView {
    /// Each hub's centre across the cassette, its lean at rest, and the seconds
    /// one turn takes: the fuller reel is the slower, as on a real one.
    private static let hubs: [(x: CGFloat, lean: CGFloat, turn: CFTimeInterval)] = [(206, 10, 5), (434, 35, 3.6)]
    private static let board: CGFloat = 640

    private let reels: [CALayer]
    private var turning = false
    private var placedSize = CGSize.zero

    override init(frame: CGRect) {
        reels = Self.hubs.map { _ in Self.hub() }
        super.init(frame: frame)
        for (reel, hub) in zip(reels, Self.hubs) {
            reel.setValue(hub.lean * .pi / 180, forKeyPath: "transform.rotation.z")
            host.addSublayer(reel)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(turning: Bool) {
        guard turning != self.turning else { return }
        self.turning = turning
        animate()
    }

    private static func hub() -> CALayer {
        let white = CGColor(red: 0.957, green: 0.949, blue: 0.969, alpha: 1)
        let side: CGFloat = 94
        let middle = CGPoint(x: side / 2, y: side / 2)
        func disc(_ radius: CGFloat, _ color: CGColor) -> CAShapeLayer {
            let layer = CAShapeLayer()
            layer.path = CGPath(
                ellipseIn: CGRect(x: middle.x - radius, y: middle.y - radius, width: radius * 2, height: radius * 2),
                transform: nil
            )
            layer.fillColor = color
            return layer
        }
        let reel = CALayer()
        reel.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        reel.addSublayer(disc(47, CGColor(gray: 0, alpha: 0.45)))
        let rim = disc(41, white)
        rim.strokeColor = CGColor(red: 0.725, green: 0.706, blue: 0.776, alpha: 1)
        rim.lineWidth = 2
        reel.addSublayer(rim)
        reel.addSublayer(disc(26, CGColor(red: 0.063, green: 0.063, blue: 0.078, alpha: 1)))
        let teeth = CGMutablePath()
        for tooth in 0..<6 {
            let turn = CGAffineTransform(translationX: middle.x, y: middle.y).rotated(by: CGFloat(tooth) * .pi / 3)
            teeth.addRoundedRect(
                in: CGRect(x: -4, y: -28.6, width: 8, height: 12.6), cornerWidth: 2, cornerHeight: 2, transform: turn
            )
        }
        let spokes = CAShapeLayer()
        spokes.path = teeth
        spokes.fillColor = white
        reel.addSublayer(spokes)
        return reel
    }

    override func place() {
        guard bounds.size != placedSize else { return }
        placedSize = bounds.size
        let unit = bounds.width / Self.board
        withoutActions {
            // The reels keep their own size and the host is scaled, so a turn
            // and a resize never fight over one transform.
            host.sublayerTransform = CATransform3DMakeScale(unit, unit, 1)
            for (reel, hub) in zip(reels, Self.hubs) {
                // The scale is about the host's anchor: its middle on iOS, its
                // corner on the Mac.
                let pivot = CGPoint(x: bounds.width * host.anchorPoint.x, y: bounds.height * host.anchorPoint.y)
                reel.position = CGPoint(
                    x: pivot.x + (hub.x * unit - pivot.x) / max(unit, 0.001),
                    y: pivot.y + (180 * unit - pivot.y) / max(unit, 0.001)
                )
            }
        }
    }

    override func animate() {
        let key = "turn"
        let path = "transform.rotation.z"
        withoutActions {
            for (reel, hub) in zip(reels, Self.hubs) {
                // Held where it stopped, and picked up from there.
                let angle = ((reel.presentation() ?? reel).value(forKeyPath: path) as? CGFloat) ?? 0
                reel.removeAnimation(forKey: key)
                reel.setValue(angle, forKeyPath: path)
                guard turning, window != nil else { continue }
                let turn = CABasicAnimation(keyPath: path)
                turn.fromValue = angle
                turn.toValue = angle - 2 * .pi
                turn.duration = hub.turn
                turn.repeatCount = .infinity
                turn.isRemovedOnCompletion = false
                reel.add(turn, forKey: key)
            }
        }
    }
}
