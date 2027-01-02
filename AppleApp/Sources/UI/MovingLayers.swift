import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif
import AntaraShared

#if os(iOS)
typealias LayersRepresentable = UIViewRepresentable
typealias LayersBase = UIView
#else
typealias LayersRepresentable = NSViewRepresentable
typealias LayersBase = NSView
#endif

/// A view whose layers are moved by Core Animation, for the reason
/// `PlayingBars` gives: the render server runs the motion, and the app does no
/// work per frame. `place` lays the layers out, `animate` starts or stops them.
class MovingLayersView: LayersBase {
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
