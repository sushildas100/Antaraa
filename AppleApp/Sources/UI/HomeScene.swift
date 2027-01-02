import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif
import AntaraShared

/// Which of Home's four skies an hour belongs to. The Android app keeps the
/// same hours, in HomeScene.kt, and draws the same scene.
enum DayPart: CaseIterable {
    case morning, afternoon, evening, night

    /// `hour` from 0 to 23.
    static func at(hour: Int) -> DayPart {
        switch hour {
        case 5..<12: .morning
        case 12..<17: .afternoon
        case 17..<20: .evening
        default: .night
        }
    }
}

/// What stands behind the top of Home: hills under the sky of the hour, with a
/// record for a sun. The record turns while a song plays; the clouds, the mist,
/// the birds and the stars are always gently on the move.
///
/// It dissolves into whatever it is drawn over, so it has no edge of its own.
/// It stands on its bottom edge: given more room than `height`, its sky reaches
/// higher.
struct HomeScene: View {
    static let height = SceneBoard.height * SceneBoard.unit

    @Environment(PlaybackController.self) private var controller
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        TimelineView(.everyMinute) { context in
            HomeSceneLayers(
                part: .at(hour: Calendar.current.component(.hour, from: context.date)),
                dark: colorScheme == .dark,
                playing: controller.isPlaying,
                still: reduceMotion,
                mirrored: layoutDirection == .rightToLeft
            )
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct HomeSceneLayers: LayersRepresentable {
    let part: DayPart
    let dark: Bool
    let playing: Bool
    let still: Bool
    let mirrored: Bool

    private func update(_ view: HomeSceneView) {
        view.configure(part: part, dark: dark, playing: playing, still: still, mirrored: mirrored)
    }

    #if os(iOS)
    func makeUIView(context: Context) -> HomeSceneView { HomeSceneView(frame: .zero) }
    func updateUIView(_ view: HomeSceneView, context: Context) { update(view) }
    #else
    func makeNSView(context: Context) -> HomeSceneView { HomeSceneView(frame: .zero) }
    func updateNSView(_ view: HomeSceneView, context: Context) { update(view) }
    #endif
}

// MARK: - The view

private final class HomeSceneView: MovingLayersView {
    /// Everything that decides how the scene is drawn, as against how it moves.
    private struct Look: Equatable {
        var part = DayPart.morning
        var dark = false
        var size = CGSize.zero
        var scale: CGFloat = 0
    }

    /// The sky last shown, so its sun rises once and not each time Home is
    /// come back to.
    private static var risen: DayPart?

    /// The scene, in the board's units, under the mask it dissolves through.
    private let stage = CALayer()
    private let fade = CALayer()
    private var scene: SceneLayers?
    private var part: DayPart?
    private var dark = false
    private var look = Look()
    private var playing = false
    private var still = false
    private var mirrored = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        host.masksToBounds = true
        stage.anchorPoint = .zero
        fade.anchorPoint = .zero
        stage.mask = fade
        host.addSublayer(stage)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(part: DayPart, dark: Bool, playing: Bool, still: Bool, mirrored: Bool) {
        let moves = playing != self.playing || still != self.still
        self.part = part
        self.dark = dark
        self.playing = playing
        self.still = still
        self.mirrored = mirrored
        place()
        if moves { animate() }
    }

    private var displayScale: CGFloat {
        #if os(iOS)
        max(traitCollection.displayScale, 2)
        #else
        window?.backingScaleFactor ?? 2
        #endif
    }

    /// A Mac with a mouse keeps its scroll bar in view, in a strip of its own
    /// that the scene would otherwise stop dead at.
    private var besideScroller: Bool {
        #if os(iOS)
        false
        #else
        NSScroller.preferredScrollerStyle == .legacy
        #endif
    }

    override func place() {
        guard let part, bounds.width > 0, bounds.height > 0 else { return }
        let unit = SceneBoard.unit
        var width = bounds.width
        #if os(macOS)
        // Drawn a little wider than the page, so that resizing the window moves
        // the scene and only now and then draws it again.
        width = (width / 160).rounded(.up) * 160
        #endif
        let size = CGSize(width: width / unit, height: bounds.height / unit)
        let next = Look(part: part, dark: dark, size: size, scale: displayScale * unit)
        withoutActions {
            stage.bounds = CGRect(origin: .zero, size: size)
            let left = (bounds.width - width) / 2
            stage.position = CGPoint(x: mirrored ? left + width : left, y: 0)
            stage.transform = CATransform3DMakeScale(mirrored ? -unit : unit, unit, 1)
            // The mask is the page's width, not the drawing's.
            fade.frame = CGRect(
                x: -left / unit, y: 0, width: bounds.width / unit, height: bounds.height / unit
            )
        }
        guard next != look else { return }
        let old = scene
        // Only a change of the hour or the theme is a change to watch.
        let fades = old != nil && look.size == next.size && !still && window != nil
        look = next
        let scene = SceneLayers(part: part, dark: dark, size: size, scale: next.scale)
        self.scene = scene
        withoutActions {
            fade.contents = SceneBoard.fade(height: size.height, trailing: besideScroller ? 0.06 : 0)
            stage.addSublayer(scene.root)
        }
        if fades, let old {
            CATransaction.begin()
            CATransaction.setCompletionBlock { old.root.removeFromSuperlayer() }
            let appear = CABasicAnimation(keyPath: "opacity")
            appear.fromValue = 0
            appear.toValue = 1
            appear.duration = 1.4
            scene.root.add(appear, forKey: "appear")
            CATransaction.commit()
        } else {
            old?.root.removeFromSuperlayer()
        }
        if Self.risen != part, !still { scene.rise() }
        Self.risen = part
        animate()
    }

    override func animate() {
        withoutActions {
            scene?.drift(!still && window != nil)
            scene?.turn(playing && !still && window != nil)
        }
    }
}

// MARK: - The board

/// The measurements the scene is drawn to: a board 372 units tall and as wide
/// as the page. Places across it are given for a board 720 wide, a usual
/// phone's, and keep their proportion on a wider one.
private enum SceneBoard {
    static let unit: CGFloat = 0.5
    static let height: CGFloat = 372
    static let phone: CGFloat = 720

    /// How the scene dissolves into the page: gradually, and over most of its
    /// height, so there is no edge.
    private static let fading: [(CGFloat, CGFloat)] = [
        (0, 1), (0.34, 1), (0.46, 0.93), (0.58, 0.74), (0.70, 0.45), (0.82, 0.19), (0.92, 0.05), (1, 0),
    ]

    /// The mask for a scene `full` units tall, going also over the last
    /// `trailing` part of its width.
    static func fade(height full: CGFloat, trailing: CGFloat) -> CGImage? {
        let sky = full - height
        return picture(CGSize(width: trailing > 0 ? 200 : 1, height: full), scale: 1) { context in
            context.fill(
                fading.map { (($0.0 * height + sky) / full, CGColor(gray: 0, alpha: $0.1)) },
                from: 0, to: full
            )
            guard trailing > 0 else { return }
            context.setBlendMode(.destinationIn)
            context.fill(
                [(0, CGColor(gray: 0, alpha: 1)), (1, CGColor(gray: 0, alpha: 0))],
                from: 200 * (1 - trailing), to: 199, across: true
            )
        }
    }

    /// A picture of `size` units at `scale` pixels to the unit, drawn with y
    /// running down.
    static func picture(_ size: CGSize, scale: CGFloat, draw: (CGContext) -> Void) -> CGImage? {
        let (width, height) = (Int((size.width * scale).rounded(.up)), Int((size.height * scale).rounded(.up)))
        guard width > 0, height > 0,
              let context = CGContext(
                  data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: CGFloat(width) / size.width, y: -CGFloat(height) / size.height)
        draw(context)
        return context.makeImage()
    }

    /// A number from 0 to 1 that is always the same for the same `index`.
    static func scatter(_ index: Int) -> CGFloat {
        var h = UInt32(truncatingIfNeeded: index) &* 374_761_393 &+ 668_265_263
        h = (h ^ (h >> 13)) &* 1_274_126_177
        h ^= h >> 16
        return CGFloat(h & 0xFFFF) / 65535
    }
}

/// One line of hills, far to near. Its crest keeps within `swell` above `base`;
/// `stretch` and `rough` shape it, and `left` and `right` are how much higher
/// the land stands at either side, which leaves the valley the sun sits in. It
/// sways `drift` units to either side, the nearer the further.
private struct Ridge {
    let base: CGFloat
    let swell: CGFloat
    let stretch: CGFloat
    let rough: CGFloat
    let left: CGFloat
    let right: CGFloat
    let drift: CGFloat
    let seeds: [Int]

    /// How far the hills are drawn past either side: more than any of them sways.
    static let margin: CGFloat = 48

    static let all = [
        Ridge(base: 163.4, swell: 46, stretch: 0.0052, rough: 0.42, left: 4, right: 10, drift: 3,
              seeds: [2_458_324, 912_976, 2_840_776, 1_447_465, 2_265_277]),
        Ridge(base: 182.8, swell: 46, stretch: 0.0068, rough: 0.44, left: 12, right: 16, drift: 6,
              seeds: [211_844, 1_609_157, 604_882, 530_968, 2_073_269]),
        Ridge(base: 203.0, swell: 40, stretch: 0.0085, rough: 0.44, left: 26, right: 26, drift: 11,
              seeds: [2_969_022, 1_528_756, 1_733_602, 1_927_862, 1_778_709]),
        Ridge(base: 219.5, swell: 36, stretch: 0.0105, rough: 0.42, left: 46, right: 40, drift: 17,
              seeds: [2_989_880, 2_685_462, 916_074, 629_892, 474_152]),
        Ridge(base: 241.9, swell: 30, stretch: 0.0125, rough: 0.36, left: 76, right: 54, drift: 25,
              seeds: [648_668, 982_129, 2_347_505, 1_253_387, 2_208_992]),
    ]

    private static func roll(_ x: CGFloat, _ seed: Int) -> CGFloat {
        let whole = x.rounded(.down)
        let part = x - whole
        let ease = part * part * (3 - 2 * part)
        let i = Int(whole) + seed
        return SceneBoard.scatter(i) * (1 - ease) + SceneBoard.scatter(i + 1) * ease
    }

    /// How far down the board the crest is at `x`, on a board `width` wide.
    func line(_ x: CGFloat, width: CGFloat) -> CGFloat {
        var height: CGFloat = 0
        var share: CGFloat = 1
        var stretch = self.stretch
        for seed in seeds {
            height += share * (1 - abs(2 * Self.roll(x * stretch, seed) - 1))
            share *= rough
            stretch *= 2.07
        }
        let at = x * SceneBoard.phone / width
        let (toLeft, toRight) = ((at - 30) / 150, (at - 730) / 120)
        let sides = left * exp(-toLeft * toLeft) + right * exp(-toRight * toRight)
        return base - swell * height / 1.94 - sides
    }
}

/// A colour to mix, channel by channel.
private struct Ink {
    let r, g, b: CGFloat

    init(_ hex: UInt32) {
        r = CGFloat(hex >> 16 & 0xFF) / 255
        g = CGFloat(hex >> 8 & 0xFF) / 255
        b = CGFloat(hex & 0xFF) / 255
    }

    private init(r: CGFloat, g: CGFloat, b: CGFloat) { (self.r, self.g, self.b) = (r, g, b) }

    func mixed(with other: Ink, _ t: CGFloat) -> Ink {
        Ink(r: r + (other.r - r) * t, g: g + (other.g - g) * t, b: b + (other.b - b) * t)
    }

    func alpha(_ alpha: CGFloat) -> CGColor {
        CGColor(srgbRed: r, green: g, blue: b, alpha: alpha)
    }

    var solid: CGColor { alpha(1) }

    static let white = Ink(0xFFFFFF)
}

/// One sky's colours. `face`, `groove`, `label` and `hole` are the record's,
/// which is its sun or moon.
private struct Palette {
    let sky: [Ink]
    let far, near, mist, glow, face, groove, label, hole: Ink

    private init(_ sky: [UInt32], _ far: UInt32, _ near: UInt32, _ mist: UInt32, _ glow: UInt32, _ record: [UInt32]) {
        self.sky = sky.map(Ink.init)
        (self.far, self.near, self.mist, self.glow) = (Ink(far), Ink(near), Ink(mist), Ink(glow))
        (face, groove, label, hole) = (Ink(record[0]), Ink(record[1]), Ink(record[2]), Ink(record[3]))
    }

    static func of(_ part: DayPart, dark: Bool) -> Palette {
        switch (part, dark) {
        case (.morning, true):
            Palette([0x5B6FD6, 0xC98FD0, 0xFFB59A, 0xFFE3B0], 0xF0A7AE, 0x33224F, 0xFFD9BD, 0xFFD28A,
                    [0xFFF1CF, 0xF3B873, 0xFF8F5A, 0xFFF1CF])
        case (.morning, false):
            Palette([0xA7B9FF, 0xDCC3F5, 0xFFC9CF, 0xFFE7CC], 0xFFC3C0, 0xC391CF, 0xFFF3EA, 0xFFF0C2,
                    [0xFFFAF0, 0xFFC98F, 0xFF9A6E, 0xFFFAF0])
        case (.afternoon, true):
            Palette([0x1F6FE5, 0x4EA6F8, 0x9FD6FF, 0xD9F3FF], 0x9FD0EE, 0x0F3A4A, 0xDFF5FF, 0xFFF3C4,
                    [0xFFFBE8, 0xF5CF6B, 0xFFB52E, 0xFFFBE8])
        case (.afternoon, false):
            Palette([0x7CC0FF, 0xA5D6FF, 0xCFEAFF, 0xF0FBFF], 0xBFE3F7, 0x63B4C6, 0xFFFFFF, 0xFFFBE0,
                    [0xFFFFFF, 0xFFD877, 0xFFBE3D, 0xFFFFFF])
        case (.evening, true):
            Palette([0x2A1055, 0x8F2A78, 0xF2566B, 0xFFB04F], 0xC23E74, 0x1F0A33, 0xFF8D63, 0xFF9A4A,
                    [0xFFE6B8, 0xFF9A4A, 0xFF5A5F, 0xFFE6B8])
        case (.evening, false):
            Palette([0xB99AF2, 0xF0A5D2, 0xFFB0A6, 0xFFD9A3], 0xFFA9A4, 0xA673CC, 0xFFE9DC, 0xFFE2A6,
                    [0xFFF6E2, 0xFFB267, 0xFF7A73, 0xFFF6E2])
        case (.night, true):
            Palette([0x050617, 0x171449, 0x332A7C, 0x473A9C], 0x3B3488, 0x070718, 0x5B50B8, 0xB9B4FF,
                    [0xF2EFFF, 0xB6AEE6, 0xCFC8F5, 0x171449])
        case (.night, false):
            Palette([0x7F86E0, 0xA09FEC, 0xC2BCF7, 0xE2DBFF], 0xB9B2F3, 0x7C76D2, 0xF4F1FF, 0xFFFFFF,
                    [0xFFFFFF, 0xCFC8FB, 0xB3A9F2, 0x8F8AE0])
        }
    }
}

private extension CGContext {
    private func ramp(_ stops: [(CGFloat, CGColor)]) -> CGGradient? {
        CGGradient(
            colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
            colors: stops.map { $0.1.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil) ?? $0.1 } as CFArray,
            locations: stops.map(\.0)
        )
    }

    /// Fills the clip with `stops` running down from `start` to `end`, or `across`.
    func fill(_ stops: [(CGFloat, CGColor)], from start: CGFloat, to end: CGFloat, across: Bool = false) {
        guard let gradient = ramp(stops) else { return }
        drawLinearGradient(
            gradient, start: CGPoint(x: across ? start : 0, y: across ? 0 : start),
            end: CGPoint(x: across ? end : 0, y: across ? 0 : end),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }

    /// Fills the clip with `stops` running out from `center`, `rx` by `ry`.
    func glow(_ stops: [(CGFloat, CGColor)], at center: CGPoint, rx: CGFloat, ry: CGFloat) {
        guard let gradient = ramp(stops) else { return }
        saveGState()
        translateBy(x: center.x, y: center.y)
        scaleBy(x: 1, y: ry / rx)
        drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: rx, options: [])
        restoreGState()
    }

    func disc(_ radius: CGFloat, at center: CGPoint, _ color: CGColor) {
        setFillColor(color)
        fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    /// A slice of a disc, from `start` through `sweep` degrees clockwise.
    func slice(_ radius: CGFloat, at center: CGPoint, start: CGFloat, sweep: CGFloat, _ color: CGColor) {
        setFillColor(color)
        move(to: center)
        addArc(
            center: center, radius: radius,
            startAngle: start * .pi / 180, endAngle: (start + sweep) * .pi / 180, clockwise: false
        )
        closePath()
        fillPath()
    }
}

// MARK: - One sky

/// The layers of one sky, in the board's units. Each is drawn once and then
/// only moved, by Core Animation, so the scene costs the app nothing per frame.
private final class SceneLayers {
    let root = CALayer()

    private let part: DayPart
    private let dark: Bool
    private let colors: Palette
    private let size: CGSize
    private let scale: CGFloat
    /// The top of the board, below whatever extra sky there is.
    private let top: CGFloat
    /// How much wider the page is than a phone's.
    private let wide: CGFloat

    /// The record with the light around it, which rise together.
    private let sun = CALayer()
    private let record = CALayer()
    private var motions: [() -> Void] = []
    private var movers: [CALayer] = []

    init(part: DayPart, dark: Bool, size: CGSize, scale: CGFloat) {
        self.part = part
        self.dark = dark
        self.size = size
        self.scale = scale
        colors = .of(part, dark: dark)
        top = size.height - SceneBoard.height
        wide = size.width / SceneBoard.phone
        root.anchorPoint = .zero
        root.bounds = CGRect(origin: .zero, size: size)
        addSky()
        if part == .night { addNight() }
        addSun()
        addClouds()
        for index in Ridge.all.indices {
            addHills(index)
            if (1...3).contains(index) { addMist(index) }
        }
        if part != .night { addBirds() }
    }

    // MARK: Motion

    func drift(_ moving: Bool) {
        for layer in movers { layer.removeAllAnimations() }
        if moving { for start in motions { start() } }
    }

    /// One turn of the record takes nine seconds. It is held where it stops,
    /// and picked up from there.
    func turn(_ turning: Bool) {
        let path = "transform.rotation.z"
        let angle = ((record.presentation() ?? record).value(forKeyPath: path) as? CGFloat) ?? 0
        record.removeAnimation(forKey: "turn")
        record.setValue(angle, forKeyPath: path)
        guard turning else { return }
        let turn = CABasicAnimation(keyPath: path)
        turn.fromValue = angle
        turn.toValue = angle + 2 * .pi
        turn.duration = 9
        turn.repeatCount = .infinity
        turn.isRemovedOnCompletion = false
        record.add(turn, forKey: "turn")
    }

    func rise() {
        let rise = CABasicAnimation(keyPath: "transform.translation.y")
        rise.fromValue = 70
        rise.toValue = 0
        rise.duration = 2.4
        rise.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
        sun.add(rise, forKey: "rise")
    }

    /// Runs `path` on `layer` from one value to the other and back, easing at
    /// both ends, `period` seconds each way, `start` of a way into it.
    private func sway(
        _ layer: CALayer, _ path: String, _ from: CGFloat, _ to: CGFloat, period: CFTimeInterval, start: Double = 0.5
    ) {
        if !movers.contains(where: { $0 === layer }) { movers.append(layer) }
        motions.append { [unowned layer] in
            let sway = CABasicAnimation(keyPath: path)
            sway.fromValue = from
            sway.toValue = to
            sway.duration = period
            sway.autoreverses = true
            sway.repeatCount = .infinity
            sway.timeOffset = period * start
            sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            sway.isRemovedOnCompletion = false
            layer.add(sway, forKey: path)
        }
    }

    // MARK: Pieces

    /// A layer over `frame`, filled with a picture drawn in the frame's own
    /// coordinates. Soft things need few `detail` pixels.
    private func piece(_ frame: CGRect, detail: CGFloat = 1, in parent: CALayer? = nil, draw: (CGContext) -> Void) -> CALayer {
        let layer = CALayer()
        layer.frame = frame
        layer.contents = SceneBoard.picture(frame.size, scale: scale * detail) { context in
            context.translateBy(x: -frame.minX, y: -frame.minY)
            draw(context)
        }
        (parent ?? root).addSublayer(layer)
        return layer
    }

    /// A place on the board, its `x` on a phone's.
    private func place(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * wide, y: top + y) }

    private func addSky() {
        let sky = CALayer()
        sky.frame = root.bounds
        sky.contents = SceneBoard.picture(CGSize(width: 1, height: size.height), scale: 1) { context in
            let stops = zip([0, 0.4, 0.72, 1] as [CGFloat], colors.sky).map { ($0, $1.solid) }
            context.fill(stops, from: top, to: top + 200)
        }
        root.addSublayer(sky)
    }

    private var mistDensity: CGFloat { dark ? 0.5 : 0.95 }

    /// Ovals of mist on one layer, each denser toward its middle.
    private func haze(_ ovals: [(center: CGPoint, rx: CGFloat, ry: CGFloat, alpha: CGFloat)]) -> CALayer {
        let frame = ovals.reduce(CGRect.null) {
            $0.union(CGRect(x: $1.center.x - $1.rx, y: $1.center.y - $1.ry, width: $1.rx * 2, height: $1.ry * 2))
        }
        return piece(frame, detail: 0.4) { context in
            for oval in ovals {
                let density = mistDensity * oval.alpha
                context.glow(
                    [(0, colors.mist.alpha(density)), (1, colors.mist.alpha(0))],
                    at: oval.center, rx: oval.rx, ry: oval.ry
                )
            }
        }
    }

    private func shape(_ path: CGPath) -> CAShapeLayer {
        let layer = CAShapeLayer()
        layer.path = path
        layer.fillColor = Ink.white.solid
        layer.contentsScale = scale
        root.addSublayer(layer)
        return layer
    }

    private func addNight() {
        let lights = haze([(place(230, 70), 330 * wide, 46, 0.34), (place(560, 30), 300 * wide, 50, 0.3)])
        sway(lights, "transform.translation.x", -75, 75, period: 15)

        // The stars twinkle to five beats, those of one beat on one layer.
        let beats: [(period: CFTimeInterval, light: Float)] = [(3.2, 0.7), (2.3, 0.6), (4.1, 0.85), (2.8, 0.55), (5, 0.9)]
        let moon = place(Self.sunPlace(part).x, Self.sunPlace(part).y)
        // Extra sky past the top of the screen needs no more stars than show.
        let above = min(top, 240)
        let depth = above + 158
        let count = Int(95 * wide * depth / 158)
        let paths = beats.map { _ in CGMutablePath() }
        for i in 0..<count {
            let at = CGPoint(
                x: SceneBoard.scatter(i * 5) * size.width, y: top - above + SceneBoard.scatter(i * 5 + 1) * depth
            )
            let radius = 0.8 + 1.6 * pow(SceneBoard.scatter(i * 5 + 2), 3)
            guard hypot(at.x - moon.x, at.y - moon.y) > Self.sunPlace(part).radius + 14 else { continue }
            paths[i % beats.count].addEllipse(
                in: CGRect(x: at.x - radius, y: at.y - radius, width: radius * 2, height: radius * 2)
            )
        }
        for (index, beat) in beats.enumerated() {
            let stars = shape(paths[index])
            stars.opacity = beat.light
            sway(stars, "opacity", CGFloat(beat.light) * 0.15, CGFloat(beat.light), period: beat.period, start: Double(index) * 0.43)
        }
        // The four larger ones have points.
        for (index, spot) in [(226, 92), (520, 58), (300, 128), (120, 112)].enumerated() {
            let at = place(CGFloat(spot.0), CGFloat(spot.1))
            let points = CGMutablePath()
            points.move(to: CGPoint(x: at.x, y: at.y - 9))
            for (dx, dy) in [(9, 0), (0, 9), (-9, 0), (0, -9)] as [(CGFloat, CGFloat)] {
                points.addQuadCurve(to: CGPoint(x: at.x + dx, y: at.y + dy), control: at)
            }
            sway(shape(points), "opacity", 0.15, 1, period: beats[index].period, start: Double(index) * 0.43)
        }

        let tail = place(176, 62)
        let streak = piece(CGRect(x: tail.x - 4, y: tail.y - 4, width: 94, height: 34)) { context in
            context.setLineWidth(2.8)
            context.setLineCap(.round)
            context.move(to: tail)
            context.addLine(to: CGPoint(x: tail.x + 86, y: tail.y + 26))
            context.replacePathWithStrokedPath()
            context.clip()
            context.glow(
                [(0, Ink.white.solid), (1, Ink.white.alpha(0))],
                at: CGPoint(x: tail.x + 87, y: tail.y + 26), rx: 90, ry: 90
            )
        }
        streak.opacity = 0
        movers.append(streak)
        motions.append { [unowned streak] in
            // Seen for a fifth of each nine seconds.
            func flight(_ path: String, _ values: [CGFloat], _ times: [NSNumber]) -> CAKeyframeAnimation {
                let animation = CAKeyframeAnimation(keyPath: path)
                animation.values = values
                animation.keyTimes = times
                return animation
            }
            let across = flight("transform.translation.x", [-170, -170, -65, 250, 250], [0, 0.62, 0.72, 0.82, 1])
            let down = flight("transform.translation.y", [-52, -52, -20, 76, 76], [0, 0.62, 0.72, 0.82, 1])
            let light = flight("opacity", [0, 0, 1, 1, 0, 0], [0, 0.62, 0.67, 0.77, 0.82, 1])
            let group = CAAnimationGroup()
            group.animations = [across, down, light]
            group.duration = 9
            group.repeatCount = .infinity
            group.isRemovedOnCompletion = false
            streak.add(group, forKey: "flight")
        }
    }

    /// The record's place in a sky, its radius, and how far it lights the air
    /// around it.
    private static func sunPlace(_ part: DayPart) -> (x: CGFloat, y: CGFloat, radius: CGFloat, reach: CGFloat) {
        switch part {
        case .morning: (262, 136, 50, 200)
        case .afternoon: (372, 96, 44, 180)
        case .evening: (452, 132, 56, 235)
        case .night: (404, 96, 42, 150)
        }
    }

    private func addSun() {
        let spot = Self.sunPlace(part)
        let at = place(spot.x, spot.y)
        let r = spot.radius
        sun.frame = root.bounds
        root.addSublayer(sun)

        let light = piece(
            CGRect(x: at.x - spot.reach, y: at.y - spot.reach, width: spot.reach * 2, height: spot.reach * 2),
            detail: 0.5, in: sun
        ) { context in
            context.glow(
                [(0, colors.glow.alpha(0.9)), (0.3, colors.glow.alpha(0.42)), (1, colors.glow.alpha(0))],
                at: at, rx: spot.reach, ry: spot.reach
            )
        }
        sway(light, "opacity", 0.72, 1, period: 5, start: 1)

        record.frame = CGRect(x: at.x - r - 1, y: at.y - r - 1, width: r * 2 + 2, height: r * 2 + 2)
        record.contents = SceneBoard.picture(record.bounds.size, scale: scale) { context in
            let middle = CGPoint(x: r + 1, y: r + 1)
            context.disc(r, at: middle, colors.face.solid)
            context.setStrokeColor(colors.groove.alpha(0.55))
            context.setLineWidth(1.1)
            for groove in stride(from: r - 5, to: r * 0.42, by: -4.6) {
                context.strokeEllipse(in: CGRect(x: middle.x - groove, y: middle.y - groove, width: groove * 2, height: groove * 2))
            }
            // Two glints, without which a turning record looks still.
            context.slice(r, at: middle, start: -69.9, sweep: 18.7, Ink.white.alpha(0.55))
            context.slice(r, at: middle, start: 110.1, sweep: 18.7, Ink.white.alpha(0.55))
            context.disc(r * 0.34, at: middle, colors.label.solid)
            context.slice(r * 0.34, at: middle, start: 0, sweep: 180, CGColor(gray: 0, alpha: 0.1))
            context.disc(r * 0.06, at: middle, colors.hole.solid)
        }
        sun.addSublayer(record)
    }

    private func addClouds() {
        /// Its left end, its height and width, how solid it is, and its drift.
        typealias Cloud = (x: CGFloat, y: CGFloat, width: CGFloat, light: Float)
        let clouds: [Cloud] = switch part {
        case .morning: [(388, 86, 128, 0.58), (150, 74, 70, 0.5), (500, 126, 80, 0.52)]
        case .afternoon: [(176, 98, 104, 0.9), (474, 54, 76, 0.8), (446, 124, 118, 0.7)]
        case .evening: [(170, 88, 120, 0.34), (508, 84, 84, 0.4), (300, 62, 90, 0.28)]
        case .night: []
        }
        let drifts: [(period: CFTimeInterval, start: Double)] = [(26, 0.4), (34, 1.4), (21, 0.5)]
        for (cloud, drift) in zip(clouds, drifts) {
            let w = cloud.width
            let middle = place(cloud.x + w * 0.43, cloud.y + 4)
            let frame = CGRect(x: middle.x - w * 0.57, y: middle.y - 15, width: w * 1.14, height: 30)
            let layer = piece(frame) { context in
                context.setFillColor(Ink.white.solid)
                func puff(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) {
                    context.addPath(CGPath(
                        roundedRect: CGRect(x: frame.minX + x, y: frame.minY + y, width: width, height: height),
                        cornerWidth: height / 2, cornerHeight: height / 2, transform: nil
                    ))
                    context.fillPath()
                }
                puff(w * 0.14, 11, w, 14)
                puff(w * 0.34, 0, w * 0.46, 20)
                puff(0, 21, w * 0.62, 9)
            }
            layer.opacity = min(cloud.light * (dark ? 1 : 1.25), 1)
            sway(layer, "transform.translation.x", -46, 64, period: drift.period, start: drift.start)
        }
    }

    private func addHills(_ index: Int) {
        let ridge = Ridge.all[index]
        let nearest = index == Ridge.all.count - 1
        let far = CGFloat(index) / CGFloat(Ridge.all.count - 1)
        // No taller than is seen: the next line of hills covers the rest.
        let high = top + ridge.base - ridge.swell - max(ridge.left, ridge.right) - (nearest ? 34 : 2)
        let low = nearest ? size.height : top + Ridge.all[index + 1].base + 4
        let margin = Ridge.margin
        let frame = CGRect(x: -margin, y: high, width: size.width + margin * 2, height: low - high)

        let crest = CGMutablePath()
        for x in stride(from: -margin, through: size.width + margin + 4, by: 4) {
            let at = CGPoint(x: x, y: top + ridge.line(x, width: size.width))
            if x == -margin { crest.move(to: at) } else { crest.addLine(to: at) }
        }
        let land = CGMutablePath()
        land.addPath(crest)
        land.addLine(to: CGPoint(x: frame.maxX + 4, y: low))
        land.addLine(to: CGPoint(x: frame.minX, y: low))
        land.closeSubpath()

        let color = colors.far.mixed(with: colors.near, pow(far, 0.9))
        let misted = color.mixed(with: colors.mist, dark ? 0.5 * (1 - far) + 0.05 : 0.72 - 0.07 * CGFloat(index))
        let hills = piece(frame) { context in
            context.saveGState()
            context.addPath(land)
            context.clip()
            context.fill(
                [(0, color.solid), (1, misted.solid)],
                from: top + ridge.base - 60, to: top + ridge.base + 18 + CGFloat(index) * 8
            )
            context.restoreGState()
            if nearest {
                context.setFillColor((dark ? colors.near : colors.near.mixed(with: Ink(0x3A2A6A), 0.16)).solid)
                func plant(from: CGFloat, to: CGFloat, step: CGFloat) {
                    for at in stride(from: from, to: to, by: step) {
                        let seed = Int(at * 7)
                        let foot = at + 8 * SceneBoard.scatter(seed) - 4
                        let stand = CGPoint(x: foot, y: top + ridge.line(foot, width: size.width) + 4)
                        Self.pine(context, foot: stand, height: 17 + 16 * SceneBoard.scatter(seed + 1))
                    }
                }
                plant(from: size.width * 0.208, to: size.width * 0.375, step: 12)
                plant(from: size.width * 0.75, to: size.width + margin, step: 13)
            } else {
                // The sun catches the crest.
                context.setLineWidth(2)
                context.addPath(crest)
                context.replacePathWithStrokedPath()
                context.clip()
                let light = 0.8 * (0.9 - 0.18 * CGFloat(index))
                context.glow(
                    [(0, colors.face.alpha(light)), (1, colors.face.alpha(0))],
                    at: place(Self.sunPlace(part).x, 170), rx: 250 * wide, ry: 250 * wide
                )
            }
        }
        sway(hills, "transform.translation.x", -ridge.drift, ridge.drift, period: 18)
    }

    /// A pine standing at `foot`: four tiers and a trunk.
    private static func pine(_ context: CGContext, foot: CGPoint, height: CGFloat) {
        for tier in 0..<4 {
            let half = height * (0.13 + 0.075 * CGFloat(tier))
            let tip = foot.y - height + CGFloat(tier) * height * 0.2
            context.move(to: CGPoint(x: foot.x, y: tip))
            context.addLine(to: CGPoint(x: foot.x + half, y: tip + height * 0.33))
            context.addLine(to: CGPoint(x: foot.x - half, y: tip + height * 0.33))
            context.closePath()
            context.fillPath()
        }
        context.fill(CGRect(x: foot.x - 1.3, y: foot.y - height * 0.15, width: 2.6, height: height * 0.2))
    }

    private func addMist(_ index: Int) {
        let base = Ridge.all[index].base
        let i = CGFloat(index)
        let mist = haze([
            (place(230 + 90 * i, base + 6), 250 * wide, 15 + 3 * i, 0.8),
            (place(600 - 120 * i, base + 12), 200 * wide, 13 + 2 * i, 0.7),
        ])
        mist.opacity = 0.8
        let period: CFTimeInterval = [1: 13, 2: 17, 3: 11][index] ?? 13
        let start = index == 2 ? 1.5 : 0.5
        sway(mist, "transform.translation.x", -70, 80, period: period, start: start)
        sway(mist, "opacity", 0.55, 1, period: period, start: start)
    }

    private func addBirds() {
        let (x, y, color): (CGFloat, CGFloat, Ink) = switch part {
        case .morning: (430, 62, Ink(0x5A3A68))
        case .evening: (330, 72, Ink(0x3A1550))
        default: (250, 62, Ink(0x1D5B86))
        }
        let flock = CALayer()
        flock.anchorPoint = .zero
        flock.position = place(x, y)
        flock.opacity = dark ? 1 : 0.8
        root.addSublayer(flock)
        for (dx, dy, z, beat) in [(0, 0, 1, 0.62), (26, -9, 0.8, 0.5), (44, 6, 0.65, 0.55)] as [(CGFloat, CGFloat, CGFloat, Double)] {
            let wings = CGMutablePath()
            wings.move(to: CGPoint(x: -11 * z, y: -3 * z))
            wings.addQuadCurve(to: .zero, control: CGPoint(x: -5 * z, y: -8 * z))
            wings.addQuadCurve(to: CGPoint(x: 11 * z, y: -3 * z), control: CGPoint(x: 5 * z, y: -8 * z))
            let bird = CAShapeLayer()
            bird.path = wings
            bird.position = CGPoint(x: dx, y: dy)
            bird.fillColor = nil
            bird.strokeColor = color.solid
            bird.lineWidth = 2.4 * z + 0.5
            bird.lineCap = .round
            bird.lineJoin = .round
            bird.contentsScale = scale
            flock.addSublayer(bird)
            sway(bird, "transform.scale.y", 1, -0.35, period: beat, start: 0)
        }
        movers.append(flock)
        let wide = self.wide
        motions.append { [unowned flock] in
            func crossing(_ path: String, _ from: CGFloat, _ to: CGFloat) -> CABasicAnimation {
                let animation = CABasicAnimation(keyPath: path)
                animation.fromValue = from
                animation.toValue = to
                animation.duration = 24
                animation.repeatCount = .infinity
                // In the middle of the sky to begin with.
                animation.timeOffset = 24 * 0.472
                animation.isRemovedOnCompletion = false
                return animation
            }
            flock.add(crossing("transform.translation.x", -420 * wide, 470 * wide), forKey: "across")
            flock.add(crossing("transform.translation.y", 34, -26), forKey: "up")
        }
    }
}
