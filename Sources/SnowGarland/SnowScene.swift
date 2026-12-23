import SpriteKit

private struct Flake {
    let node: SKSpriteNode
    var pos: CGPoint
    var vy: CGFloat
    var phase: CGFloat
    var swayAmp: CGFloat
    var swayFreq: CGFloat
    var size: CGFloat
    var depth: Int
    var transient: Bool
    var vx: CGFloat = 0
    /// Spray from the plow is purely visual and never settles.
    var canLand = true
}

private struct DepthSpec {
    let size: ClosedRange<CGFloat>
    let speed: ClosedRange<CGFloat>
    let alpha: CGFloat
    let sway: CGFloat
    let wind: CGFloat
    let z: CGFloat
    let per1000px: Int
    let lands: Bool
}

private let depths: [DepthSpec] = [
    DepthSpec(size: 1.8...3.2, speed: 16...28, alpha: 0.45, sway: 5, wind: 0.5, z: 1, per1000px: 90, lands: false),
    DepthSpec(size: 3.2...5.2, speed: 28...46, alpha: 0.75, sway: 9, wind: 0.8, z: 4, per1000px: 70, lands: true),
    DepthSpec(size: 5.2...8.5, speed: 46...75, alpha: 0.95, sway: 14, wind: 1.2, z: 8, per1000px: 28, lands: true),
]

private final class WinState {
    var rect: CGRect
    let pile: Pile
    var garland: SKNode?
    var garlandSig = ""
    var icicles: IcicleRow?
    /// Garland and icicles are clipped to the part of the window's surroundings that no window in
    /// front covers, so bulbs, glow and icicles never show on top of an overlapping window.
    let garlandClip = SKCropNode()
    let icicleClip = SKCropNode()
    var clipSig = ""
    init(rect: CGRect, pile: Pile) { self.rect = rect; self.pile = pile }

    /// `rects`: the uncovered parts of the area around the window; `whole`: that area itself.
    func setClip(_ rects: [CGRect], whole: CGRect) {
        let sig = rects.map { "\(Int($0.minX)),\(Int($0.minY)),\(Int($0.width)),\(Int($0.height))" }.joined(separator: ";")
        guard sig != clipSig else { return }
        clipSig = sig
        // Masks cost an offscreen pass each, so only use one when something actually overlaps.
        let hidden = rects.allSatisfy { $0.width <= 0.5 || $0.height <= 0.5 }
        let unclipped = rects.count == 1 && rects[0] == whole
        for crop in [garlandClip, icicleClip] {
            crop.isHidden = hidden
            if hidden || unclipped { crop.maskNode = nil; continue }
            let mask = SKNode()
            for r in rects where r.width > 0.5 && r.height > 0.5 {
                let sp = SKSpriteNode(color: .white, size: r.size)
                sp.anchorPoint = .zero
                sp.position = r.origin
                mask.addChild(sp)
            }
            crop.maskNode = mask
        }
    }

    func removeClips() {
        garlandClip.removeFromParent()
        icicleClip.removeFromParent()
    }
}

/// `r` minus `cut`, as up to four rectangles.
func subtractRect(_ r: CGRect, _ cut: CGRect) -> [CGRect] {
    let c = r.intersection(cut)
    guard !c.isNull, c.width > 0, c.height > 0 else { return [r] }
    var out: [CGRect] = []
    if c.minY > r.minY { out.append(CGRect(x: r.minX, y: r.minY, width: r.width, height: c.minY - r.minY)) }
    if c.maxY < r.maxY { out.append(CGRect(x: r.minX, y: c.maxY, width: r.width, height: r.maxY - c.maxY)) }
    if c.minX > r.minX { out.append(CGRect(x: r.minX, y: c.minY, width: c.minX - r.minX, height: c.height)) }
    if c.maxX < r.maxX { out.append(CGRect(x: c.maxX, y: c.minY, width: r.maxX - c.maxX, height: c.height)) }
    return out
}

/// One scene per screen. Scene coordinates = screen-local points, bottom-left origin.
final class SnowScene: SKScene {
    /// Where the scene gets its input. Replace it to drive the scene from a script.
    struct Input {
        /// Cursor in Cocoa global coordinates.
        var mouse: () -> CGPoint = { NSEvent.mouseLocation }
        var buttonDown: () -> Bool = { NSEvent.pressedMouseButtons != 0 }
        /// ⌥ alone: roll a snowball.
        var rolling: () -> Bool = { NSEvent.modifierFlags.intersection([.option, .command, .control, .shift]) == .option }
    }
    var input = Input()
    /// Multiplies how fast drifts grow.
    var pileGrowth: CGFloat = 1

    let screenFrame: CGRect
    let menuBarHeight: CGFloat
    /// Bottom of the usable area (top of the Dock if it's at the bottom), scene coords.
    let visibleBottom: CGFloat

    // Winter extras
    var santaEnabled = true
    var frostEnabled = true { didSet { frost.node.isHidden = !frostEnabled } }
    var iciclesEnabled = true { didSet { icicleLayer.isHidden = !iciclesEnabled } }
    var snowmanEnabled = true { didSet { if !snowmanEnabled { snowman.removeAll() } } }
    private var santa: SantaFlight?
    private var fireworks: FireworksShow?
    private var nextSantaIn: CGFloat = .random(in: 240...480)
    private var frost: FrostLayer!
    private let icicleLayer = SKNode()
    private var menuIcicles: IcicleRow?
    private let snowman = SnowmanWorkshop()

    private var flakes: [Flake] = []
    private var windows: [CGWindowID: WinState] = [:]
    private var ground: Pile!
    private let snowLayer = SKNode()
    private let garlandLayer = SKNode()
    private var menuGarland: SKNode?
    private var lastTime: TimeInterval = 0
    private var clock: CGFloat = 0
    private var pileAccum: CGFloat = 0

    /// Window corner radius inset so piles/garlands don't float past rounded corners.
    private let cornerInset: CGFloat = 10

    var snowEnabled = true { didSet { if snowEnabled != oldValue { applySnowEnabled() } } }
    var garlandsEnabled = true { didSet { garlandLayer.isHidden = !garlandsEnabled } }
    var menuGarlandEnabled = true { didSet { if menuGarlandEnabled != oldValue { rebuildMenuGarland() } } }
    var intensity = 1 { didSet { if intensity != oldValue { resetFlakes() } } }
    var lowPower = false { didSet { if lowPower != oldValue { resetFlakes() } } }
    /// Max snow height on window tops, points (0 = no snow on windows).
    var windowPileMax: CGFloat = 6 {
        didSet { for w in windows.values { w.pile.maxH = max(0.1, windowPileMax) } }
    }
    /// 0 = natural gusts, 1 = calm, 2 = blowing left, 3 = blowing right
    var windMode = 0
    var sweepEnabled = true
    var garlandWave = false {
        didSet {
            guard garlandWave != oldValue else { return }
            for w in windows.values { w.garland?.removeFromParent(); w.garland = nil; w.garlandSig = "" }
            rebuildMenuGarland()
        }
    }
    private var dockRect: CGRect = .zero
    private var lastMouse: CGPoint?
    private var plow: Plow?
    private var lastPlowClock: CGFloat = 0
    var plowAuto = true
    /// Called once per rendered frame (used for drag tracking).
    var onFrame: (() -> Void)?

    convenience init(screen: NSScreen) {
        self.init(frame: screen.frame, visibleFrame: screen.visibleFrame)
    }

    /// `frame` and `visibleFrame` as in NSScreen: the whole screen, and the part without the menu bar and Dock.
    init(frame: CGRect, visibleFrame: CGRect) {
        screenFrame = frame
        menuBarHeight = max(0, frame.maxY - visibleFrame.maxY)
        visibleBottom = visibleFrame.minY - frame.minY
        super.init(size: frame.size)
        backgroundColor = .clear
        scaleMode = .resizeFill
        addChild(snowLayer)
        addChild(garlandLayer)
        garlandLayer.zPosition = 6
        ground = Pile(originX: 0, baseY: 0, width: size.width, maxH: 26)
        ground.setRuns([(0, Int(ceil(size.width / Pile.binW)))])
        snowLayer.addChild(ground.node)
        frost = FrostLayer(sceneSize: size, topInset: menuBarHeight)
        addChild(frost.node)
        icicleLayer.zPosition = 5.5
        addChild(icicleLayer)
        addChild(snowman.node)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func didMove(to view: SKView) {
        if flakes.isEmpty { resetFlakes() }
        rebuildMenuGarland()
        if menuIcicles == nil {
            let row = IcicleRow(width: size.width, maxLength: 22, growTime: 300)
            row.node.position = CGPoint(x: 0, y: size.height - menuBarHeight)
            row.setVisible([(0, size.width)])
            icicleLayer.addChild(row.node)
            menuIcicles = row
        }
    }

    // MARK: Flakes

    private func resetFlakes() {
        for f in flakes { f.node.removeFromParent() }
        flakes.removeAll()
        guard snowEnabled else { return }
        let mult: [CGFloat] = [0.45, 1.0, 1.9]
        let m = mult[max(0, min(2, intensity))] * (lowPower ? 0.35 : 1)
        for (d, spec) in depths.enumerated() {
            let n = Int(CGFloat(spec.per1000px) * size.width / 1000 * m)
            for _ in 0..<n {
                let p = CGPoint(x: .random(in: 0...size.width), y: .random(in: 0...size.height))
                flakes.append(makeFlake(depth: d, at: p, transient: false))
            }
        }
    }

    private func makeFlake(depth: Int, at p: CGPoint, transient: Bool) -> Flake {
        let spec = depths[depth]
        let s = CGFloat.random(in: spec.size)
        let node = SKSpriteNode(texture: Tex.flake, size: CGSize(width: s, height: s))
        node.alpha = spec.alpha * CGFloat.random(in: 0.8...1)
        node.zPosition = spec.z
        node.position = p
        snowLayer.addChild(node)
        return Flake(node: node, pos: p, vy: .random(in: spec.speed), phase: .random(in: 0...(2 * .pi)),
                     swayAmp: spec.sway * .random(in: 0.5...1.3), swayFreq: .random(in: 0.4...1.2),
                     size: s, depth: depth, transient: transient)
    }

    private func respawn(_ f: inout Flake) {
        let spec = depths[f.depth]
        f.pos = CGPoint(x: .random(in: -20...(size.width + 20)), y: size.height + .random(in: 2...30))
        f.vy = .random(in: spec.speed)
    }

    private func applySnowEnabled() {
        if snowEnabled {
            resetFlakes()
        } else {
            for f in flakes { f.node.removeFromParent() }
            flakes.removeAll()
            _ = ground.shake(maxFlakes: 0)
            for w in windows.values { _ = w.pile.shake(maxFlakes: 0) }
            snowman.removeAll()
            ground.tick(dt: 0, melt: 0)
            for w in windows.values { w.pile.tick(dt: 0, melt: 0) }
        }
    }

    private func slideOff(_ pile: Pile) {
        snowman.drop(on: pile)
        let pts = pile.shake(maxFlakes: 70)
        guard snowEnabled else { return }
        for p in pts {
            var f = makeFlake(depth: 1, at: p, transient: true)
            f.vy = .random(in: 40...90)
            flakes.append(f)
        }
    }

    // MARK: Frame loop

    override func update(_ currentTime: TimeInterval) {
        var dt = CGFloat(currentTime - lastTime)
        lastTime = currentTime
        if dt <= 0 || dt > 0.1 { dt = 1.0 / 30 }
        clock += dt
        onFrame?()

        if snowEnabled { stepFlakes(dt) }
        if sweepEnabled { sweepUnderCursor(dt) }
        stepPlow(dt)
        stepExtras(dt)

        pileAccum += dt
        if pileAccum >= 0.15 {
            ground.tick(dt: pileAccum, melt: 0.01)
            for w in windows.values { w.pile.tick(dt: pileAccum, melt: 0.004) }
            pileAccum = 0
        }
    }

    private func stepFlakes(_ dt: CGFloat) {
        let gust = sin(clock * 0.07) * 12 + sin(clock * 0.23 + 1) * 6
        let wind: CGFloat
        switch windMode {
        case 1: wind = gust * 0.15
        case 2: wind = -45 + gust * 0.6
        case 3: wind = 45 + gust * 0.6
        default: wind = gust
        }
        let piles = windows.values.map { $0.pile } + [ground!]
        var removed: [Int] = []
        let w = size.width

        for i in flakes.indices {
            var f = flakes[i]
            let spec = depths[f.depth]
            f.phase += dt * f.swayFreq
            if f.transient { f.vy = min(f.vy + 300 * dt, 170) }
            let nx = f.pos.x + (sin(f.phase) * f.swayAmp + wind * spec.wind + f.vx) * dt
            if f.vx != 0 { f.vx *= max(0, 1 - 1.5 * dt) }
            let ny = f.pos.y - f.vy * dt

            var landed = false
            if spec.lands && f.canLand {
                for p in piles {
                    guard let top = p.surfaceY(at: nx), f.pos.y >= top - 0.5, ny < top else { continue }
                    p.add(at: nx, amount: f.size * 0.35 * pileGrowth)
                    landed = true
                    break
                }
            }

            if landed || ny < -12 {
                if f.transient { removed.append(i); flakes[i] = f; continue }
                respawn(&f)
            } else {
                f.pos = CGPoint(x: nx, y: ny)
                if !f.transient {
                    if f.pos.x < -24 { f.pos.x += w + 48 } else if f.pos.x > w + 24 { f.pos.x -= w + 48 }
                }
            }
            f.node.position = f.pos
            flakes[i] = f
        }
        for i in removed.reversed() {
            flakes[i].node.removeFromParent()
            flakes.remove(at: i)
        }
    }

    // MARK: Brushing snow off with the cursor

    private func sweepUnderCursor(_ dt: CGFloat) {
        let p = mouseLocal
        defer { lastMouse = p }
        // Don't brush snow while a button is held (dragging a window, selecting text…) or while rolling a snowball.
        guard !input.buttonDown(), !snowman.isRolling else { return }
        guard let last = lastMouse, p.x >= 0, p.x <= size.width, p.y >= 0, p.y <= size.height else { return }
        let vx = (p.x - last.x) / dt, vy = (p.y - last.y) / dt
        guard vx * vx + vy * vy > 220 * 220 else { return } // only a deliberate swipe brushes snow off
        for pile in windows.values.map({ $0.pile }) + [ground!] {
            guard let top = pile.surfaceY(at: p.x), p.y >= pile.baseY - 4, p.y <= max(top, pile.baseY + 4) + 6
            else { continue }
            for q in pile.sweep(x: p.x, radius: 16) where snowEnabled {
                var f = makeFlake(depth: 1, at: q, transient: true)
                f.vx = max(-300, min(300, vx * 0.5)) + .random(in: -30...30)
                f.vy = .random(in: 20...60)
                flakes.append(f)
            }
        }
    }

    private var mouseLocal: CGPoint {
        let m = input.mouse()
        return CGPoint(x: m.x - screenFrame.minX, y: m.y - screenFrame.minY)
    }

    // MARK: Snowplow

    /// Sends the plow out now along the bottom of the screen.
    func callPlow() {
        guard plow == nil else { return }
        let p = Plow(laneWidth: size.width)
        addChild(p.node)
        plow = p
        lastPlowClock = clock
    }

    private func stepPlow(_ dt: CGFloat) {
        // Comes by itself every 5 minutes (skipped if there is hardly any snow to clear).
        if plow == nil, plowAuto, snowEnabled, clock - lastPlowClock > 300, ground.averageHeight > 1 { callPlow() }
        if let p = plow, drive(p, over: ground, dt) { plow = nil }
    }

    /// Moves a plow one frame, scraping `pile`; returns true when the plow has finished and was removed.
    private func drive(_ p: Plow, over pile: Pile, _ dt: CGFloat) -> Bool {
        let (a, b) = p.step(dt: dt, clock: clock, puffLayer: snowLayer)
        let removed = a <= b ? pile.clear(from: a, to: b) : 0
        p.addCarried(removed)
        if snowEnabled && removed > 0 {
            // Throw snow up and ahead of the blade.
            let n = min(5, Int(removed / 4) + 1)
            for _ in 0..<n {
                let at = CGPoint(x: p.bladeX + p.dir * 2, y: .random(in: 6...18))
                var f = makeFlake(depth: Int.random(in: 1...2), at: at, transient: true)
                f.vx = p.dir * (p.speed + .random(in: 30...160)) // flies ahead of the plow
                f.vy = -.random(in: 90...200) // negative = upward
                f.canLand = false
                flakes.append(f)
            }
        }
        if p.done {
            p.node.removeFromParent()
            return true
        }
        return false
    }

    // MARK: Santa, frost, icicles, snowmen

    func callSanta() {
        guard santa == nil else { return }
        let s = SantaFlight(sceneSize: size, topLimit: size.height - menuBarHeight)
        addChild(s.node)
        santa = s
    }

    var fireworksRunning: Bool { fireworks != nil }

    func startFireworks(year: Int, duration: CGFloat) {
        fireworks?.node.removeFromParent()
        let f = FireworksShow(size: size, year: year, duration: duration, density: lowPower ? 0.5 : 1)
        addChild(f.node)
        fireworks = f
    }

    func stopFireworks() { fireworks?.stop() }

    private func stepExtras(_ dt: CGFloat) {
        if let f = fireworks {
            f.step(dt: dt)
            if f.done { f.node.removeFromParent(); fireworks = nil }
        }
        let mouse = mouseLocal
        if snowmanEnabled {
            snowman.update(dt: dt, mouse: mouse, optionDown: input.rolling(), piles: windows.values.map { $0.pile } + [ground])
        }
        if frostEnabled { frost.update(dt: dt, mouse: mouse) }
        if iciclesEnabled {
            var rows: [IcicleRow] = windows.values.compactMap { $0.icicles }
            if let m = menuIcicles { rows.append(m) }
            for row in rows {
                for p in row.update(dt: dt) { drip(at: CGPoint(x: row.node.position.x + p.x, y: row.node.position.y + p.y)) }
            }
        }
        if let s = santa {
            s.step(dt: dt, trailLayer: snowLayer)
            if s.done { s.node.removeFromParent(); santa = nil }
        } else if santaEnabled {
            nextSantaIn -= dt
            if nextSantaIn <= 0 { nextSantaIn = .random(in: 600...1200); callSanta() }
        }
    }

    private func drip(at p: CGPoint) {
        let d = SKSpriteNode(texture: Tex.bulb, color: NSColor(calibratedRed: 0.75, green: 0.88, blue: 1, alpha: 1),
                             size: CGSize(width: 2.4, height: 3.4))
        d.colorBlendFactor = 1
        d.position = p
        d.zPosition = 5.6
        addChild(d)
        let fall = SKAction.moveBy(x: 0, y: -min(p.y, 260), duration: 0.9)
        fall.timingMode = .easeIn
        d.run(.sequence([.wait(forDuration: 0.4), .group([fall, .sequence([.wait(forDuration: 0.6), .fadeOut(withDuration: 0.3)])]),
                         .removeFromParent()]))
    }

    /// Icicles snapped off a moved/closed window tumble down.
    private func shatter(_ row: IcicleRow) {
        let base = row.node.position
        for (p, len) in row.snapAll() where iciclesEnabled {
            let s = SKSpriteNode(texture: Tex.bulb, color: NSColor(calibratedRed: 0.86, green: 0.94, blue: 1, alpha: 1),
                                 size: CGSize(width: 2.5 + len * 0.12, height: len))
            s.colorBlendFactor = 1
            s.alpha = 0.85
            s.position = CGPoint(x: base.x + p.x, y: base.y + p.y)
            s.zPosition = 5.6
            addChild(s)
            let fall = SKAction.moveBy(x: .random(in: -15...15), y: -.random(in: 120...220), duration: 0.8)
            fall.timingMode = .easeIn
            s.run(.sequence([.group([fall, .rotate(byAngle: .random(in: -2...2), duration: 0.8), .fadeOut(withDuration: 0.8)]),
                             .removeFromParent()]))
        }
    }

    /// Icicles along the visible part of a window's bottom edge.
    private func updateIcicles(_ s: WinState, local r: CGRect, fronts: [CGRect]) {
        let bottom = r.minY
        let lo = max(r.minX + cornerInset, 0), hi = min(r.maxX - cornerInset, size.width)
        guard bottom > visibleBottom + 6, hi - lo > 30 else {
            if let row = s.icicles { shatter(row); row.node.removeFromParent(); s.icicles = nil }
            return
        }
        var vis: [Span] = [(lo, hi)]
        for f in fronts where f.minY <= bottom + 2 && f.maxY >= bottom - 28 {
            vis = subtract(vis, (f.minX - 2, f.maxX + 2))
            if vis.isEmpty { break }
        }
        let width = r.width - 2 * cornerInset
        if s.icicles == nil || abs(s.icicles!.width - width) > 1 {
            if let old = s.icicles { shatter(old); old.node.removeFromParent() }
            let row = IcicleRow(width: width)
            s.icicleClip.addChild(row.node)
            s.icicles = row
        }
        s.icicles?.node.position = CGPoint(x: r.minX + cornerInset, y: bottom)
        s.icicles?.setVisible(vis.map { Span($0.lo - r.minX - cornerInset, $0.hi - r.minX - cornerInset) })
    }

    /// Everything slides off.
    func clearAllSnow() {
        for w in windows.values { slideOff(w.pile) }
        snowman.drop(on: ground)
        _ = ground.shake(maxFlakes: 0)
    }

    // MARK: Dock

    /// `rect` in Cocoa global coords; nil when the Dock is hidden or on another screen.
    func setDock(_ rect: CGRect?) {
        // No pile on the Dock itself; the bottom drift continues under it, kept low so it doesn't cover the icons.
        let local = rect.map { $0.offsetBy(dx: -screenFrame.minX, dy: -screenFrame.minY) } ?? .zero
        guard local.integral != dockRect.integral else { return }
        dockRect = local
        ground.setRuns([(0, Int(ceil(size.width / Pile.binW)))])
        if rect != nil, local.width > 60 {
            ground.setCap(from: local.minX - 4, to: local.maxX + 4, height: 5)
        } else {
            ground.setCap(from: 0, to: 0, height: nil)
        }
    }

    // MARK: Windows

    /// `wins` is front-to-back in Cocoa global coordinates.
    func apply(windows wins: [WinInfo]) {
        let topLimit = size.height - menuBarHeight + 1
        var fronts: [CGRect] = []
        var seen = Set<CGWindowID>()

        for info in wins {
            let r = info.rect.offsetBy(dx: -screenFrame.minX, dy: -screenFrame.minY)
            defer { fronts.append(r) }
            let top = r.maxY
            guard top > 4, top <= topLimit, r.maxX > 0, r.minX < size.width else { continue }

            let lo = max(r.minX + cornerInset, 0), hi = min(r.maxX - cornerInset, size.width)
            guard hi - lo > 30 else { continue }
            var vis: [Span] = [(lo, hi)]
            for f in fronts where f.minY <= top + 12 && f.maxY >= top - 14 {
                vis = subtract(vis, (f.minX - 2, f.maxX + 2))
                if vis.isEmpty { break }
            }
            seen.insert(info.id)
            let frontsAbove = fronts
            // Visible area around this window (decorations reach ~35pt beyond its edges).
            let around = r.insetBy(dx: -40, dy: -40)
            var clip = [around]
            for f in fronts where f.intersects(around) {
                clip = clip.flatMap { subtractRect($0, f) }
                if clip.isEmpty { break }
            }

            let state: WinState
            if let s = windows[info.id] {
                state = s
                if !rectsClose(s.rect, info.rect) && abs(s.rect.width - info.rect.width) < 1 {
                    // Moved without resizing: the pile rides along with the window.
                    s.rect = info.rect
                    s.pile.move(originX: r.minX, baseY: r.maxY)
                } else if !rectsClose(s.rect, info.rect) {
                    // Resized: snow slides off, start a fresh pile.
                    slideOff(s.pile)
                    s.pile.node.removeFromParent()
                    let fresh = makeState(info.rect, r)
                    s.removeClips()
                    if let g = s.garland { g.removeFromParent(); fresh.garlandClip.addChild(g) }
                    if let row = s.icicles { row.node.removeFromParent(); fresh.icicleClip.addChild(row.node) }
                    fresh.garland = s.garland
                    fresh.garlandSig = s.garlandSig
                    fresh.icicles = s.icicles
                    fresh.setClip(clip, whole: around)
                    windows[info.id] = fresh
                    updateWindow(fresh, local: r, visible: vis)
                    updateIcicles(fresh, local: r, fronts: frontsAbove)
                    continue
                }
            } else {
                state = makeState(info.rect, r)
                windows[info.id] = state
            }
            state.setClip(clip, whole: around)
            updateWindow(state, local: r, visible: vis)
            updateIcicles(state, local: r, fronts: frontsAbove)
        }

        for (id, s) in windows where !seen.contains(id) {
            slideOff(s.pile)
            s.pile.node.removeFromParent()
            s.garland?.removeFromParent()
            if let row = s.icicles { shatter(row); row.node.removeFromParent() }
            s.removeClips()
            windows[id] = nil
        }
    }

    private func rectsClose(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 1 && abs(a.minY - b.minY) < 1 && abs(a.width - b.width) < 1 && abs(a.height - b.height) < 1
    }

    private func makeState(_ global: CGRect, _ local: CGRect) -> WinState {
        let st = WinState(rect: global, pile: makePile(local))
        garlandLayer.addChild(st.garlandClip)
        icicleLayer.addChild(st.icicleClip)
        return st
    }

    private func makePile(_ r: CGRect) -> Pile {
        let p = Pile(originX: r.minX, baseY: r.maxY, width: r.width, maxH: max(0.1, windowPileMax))
        snowLayer.addChild(p.node)
        return p
    }

    private func updateWindow(_ s: WinState, local r: CGRect, visible: [Span]) {
        // No snow on windows that sit right under the menu bar (it would cover the menu bar),
        // or when window snow is turned off.
        let underMenu = r.maxY + windowPileMax + 2 >= size.height - menuBarHeight
        s.pile.setRuns(windowPileMax <= 0 || underMenu ? [] : visible.compactMap { s.pile.binRange($0) })

        let rel = visible.map { Span($0.lo - r.minX - cornerInset, $0.hi - r.minX - cornerInset) }
        let gw = r.width - 2 * cornerInset
        let sig = "\(Int(gw))|" + rel.map { "\(Int($0.lo)):\(Int($0.hi))" }.joined(separator: ",")
        if sig != s.garlandSig {
            s.garland?.removeFromParent()
            let g = Garland.build(width: gw, visible: rel, wave: garlandWave)
            s.garlandClip.addChild(g)
            s.garland = g
            s.garlandSig = sig
        }
        s.garland?.position = CGPoint(x: r.minX + cornerInset, y: r.maxY)
        // Maximized windows sit right under the menu bar, where the menu-bar garland already hangs.
        s.garland?.isHidden = menuGarlandEnabled && r.maxY >= size.height - menuBarHeight - 6
    }

    private func rebuildMenuGarland() {
        menuGarland?.removeFromParent()
        menuGarland = nil
        guard menuGarlandEnabled, size.width > 0 else { return }
        let g = Garland.build(width: size.width, visible: [(0, size.width)], spanTarget: 160, sagMax: 6, wave: garlandWave)
        g.position = CGPoint(x: 0, y: size.height - menuBarHeight)
        garlandLayer.addChild(g)
        menuGarland = g
    }
}
