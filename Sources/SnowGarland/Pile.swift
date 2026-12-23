import SpriteKit

/// A strip of accumulated snow resting on a horizontal edge (window top or screen bottom).
final class Pile {
    static let binW: CGFloat = 3

    private(set) var originX: CGFloat
    private(set) var baseY: CGFloat
    private(set) var bins: [CGFloat]
    var maxH: CGFloat {
        didSet { for i in bins.indices where bins[i] > maxH { bins[i] = maxH }; dirty = true }
    }
    /// Exposed bin ranges [lo, hi).
    private(set) var runs: [(Int, Int)] = []
    /// Optional lower per-bin ceiling (e.g. a thin layer under the Dock).
    private var binCap: [CGFloat]?
    let node = SKShapeNode()
    private var dirty = false
    private var ticks = 0

    init(originX: CGFloat, baseY: CGFloat, width: CGFloat, maxH: CGFloat) {
        self.originX = originX
        self.baseY = baseY
        self.maxH = maxH
        bins = Array(repeating: 0, count: max(1, Int(ceil(width / Pile.binW))))
        node.fillColor = NSColor(calibratedRed: 0.96, green: 0.98, blue: 1.0, alpha: 0.97)
        node.strokeColor = NSColor(calibratedRed: 0.82, green: 0.88, blue: 0.97, alpha: 0.7)
        node.lineWidth = 0.6
        node.isAntialiased = true
        node.zPosition = 5
        // The path is drawn relative to the pile's origin, so moving the pile is just a node move.
        node.position = CGPoint(x: originX, y: baseY)
    }

    var hasSnow: Bool { bins.contains { $0 > 0.5 } }

    func x(ofBin i: Int) -> CGFloat { originX + (CGFloat(i) + 0.5) * Pile.binW }

    /// Height of the surface at scene x, or nil if x is not on an exposed part of this pile.
    func surfaceY(at x: CGFloat) -> CGFloat? {
        let i = Int((x - originX) / Pile.binW)
        guard i >= 0, i < bins.count else { return nil }
        for r in runs where i >= r.0 && i < r.1 { return baseY + bins[i] }
        return nil
    }

    func add(at x: CGFloat, amount: CGFloat) {
        let c = Int((x - originX) / Pile.binW)
        let spread: [(Int, CGFloat)] = [(0, 1), (-1, 0.55), (1, 0.55), (-2, 0.2), (2, 0.2)]
        for (o, k) in spread {
            let i = c + o
            guard i >= 0, i < bins.count else { continue }
            bins[i] = min(binCap?[i] ?? maxH, bins[i] + amount * k)
        }
        dirty = true
    }

    func setRuns(_ new: [(Int, Int)]) {
        let same = new.count == runs.count && zip(new, runs).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 }
        if same { return }
        runs = new
        var keep = Array(repeating: false, count: bins.count)
        for r in runs { for i in r.0..<r.1 { keep[i] = true } }
        for i in bins.indices where !keep[i] { bins[i] = 0 }
        redraw() // visibility changes (e.g. while dragging over other windows) show up immediately
    }

    /// Window moved without resizing: the pile rides along with it.
    func move(originX: CGFloat, baseY: CGFloat) {
        guard originX != self.originX || baseY != self.baseY else { return }
        self.originX = originX
        self.baseY = baseY
        node.position = CGPoint(x: originX, y: baseY) // instant, no path rebuild
    }

    /// Brushes snow away within `radius` of scene x; returns points to spawn flying flakes from.
    func sweep(x: CGFloat, radius: CGFloat) -> [CGPoint] {
        let a = max(0, Int((x - radius - originX) / Pile.binW))
        let b = min(bins.count, Int((x + radius - originX) / Pile.binW) + 1)
        guard a < b else { return [] }
        var pts: [CGPoint] = []
        for i in a..<b where bins[i] > 0.6 {
            if i % 2 == 0 { pts.append(CGPoint(x: self.x(ofBin: i), y: baseY + bins[i] * 0.7)) }
            bins[i] = 0
        }
        if !pts.isEmpty { dirty = true }
        return pts
    }

    /// Limits snow height to `height` between scene x0 and x1 (nil removes the limit).
    func setCap(from x0: CGFloat, to x1: CGFloat, height: CGFloat?) {
        guard let h = height else { binCap = nil; dirty = true; return }
        var cap = Array(repeating: maxH, count: bins.count)
        let a = max(0, Int((x0 - originX) / Pile.binW)), b = min(bins.count, Int((x1 - originX) / Pile.binW) + 1)
        if a < b { for i in a..<b { cap[i] = h; bins[i] = min(bins[i], h) } }
        binCap = cap
        dirty = true
    }

    /// Scrapes the pile clean between x0 and x1; returns the removed amount (sum of heights).
    func clear(from x0: CGFloat, to x1: CGFloat) -> CGFloat {
        let a = max(0, Int((x0 - originX) / Pile.binW)), b = min(bins.count, Int((x1 - originX) / Pile.binW) + 1)
        guard a < b else { return 0 }
        var removed: CGFloat = 0
        for i in a..<b { removed += bins[i]; bins[i] = 0 }
        if removed > 0 { redraw() }
        return removed
    }

    var width: CGFloat { CGFloat(bins.count) * Pile.binW }

    var averageHeight: CGFloat { bins.reduce(0, +) / CGFloat(max(1, bins.count)) }

    /// Convert a scene-space span to bin range.
    func binRange(_ s: Span) -> (Int, Int)? {
        let a = max(0, Int(floor((s.lo - originX) / Pile.binW)))
        let b = min(bins.count, Int(ceil((s.hi - originX) / Pile.binW)))
        return b - a >= 3 ? (a, b) : nil
    }

    /// Removes all snow, returning sample points for flakes that should slide off.
    func shake(maxFlakes: Int) -> [CGPoint] {
        var pts: [CGPoint] = []
        let step = max(1, bins.count / max(1, maxFlakes))
        var i = 0
        while i < bins.count {
            if bins[i] > 1 { pts.append(CGPoint(x: x(ofBin: i), y: baseY + bins[i] * CGFloat.random(in: 0.3...1))) }
            i += step
        }
        for i in bins.indices { bins[i] = 0 }
        dirty = true
        return pts
    }

    /// Settle slopes, let edges crumble, melt slowly; redraw if anything changed. Called ~7x/s.
    func tick(dt: CGFloat, melt: CGFloat) {
        ticks += 1
        for r in runs where r.1 - r.0 > 1 {
            for pass in 0..<2 {
              // alternate direction so the pile doesn't drift sideways
              for k in 0..<(r.1 - r.0 - 1) {
                let i = pass == 0 ? r.0 + k : r.1 - 2 - k
                let d = bins[i] - bins[i + 1]
                if abs(d) > 0.8 {
                    let m = (abs(d) - 0.8) * 0.35 * (d > 0 ? 1 : -1)
                    bins[i] -= m
                    bins[i + 1] += m
                    dirty = true
                }
              }
            }
            bins[r.0] *= 0.97
            bins[r.1 - 1] *= 0.97
        }
        if let cap = binCap { for i in bins.indices where bins[i] > cap[i] { bins[i] = cap[i] } }
        if melt > 0 {
            for i in bins.indices where bins[i] > 0 { bins[i] = max(0, bins[i] - melt * dt) }
            if ticks % 14 == 0 { dirty = true }
        }
        if dirty { redraw() }
    }

    private func redraw() {
        dirty = false
        let p = CGMutablePath()
        for r in runs {
            let (a, b) = r
            guard b > a, bins[a..<b].contains(where: { $0 > 0.4 }) else { continue }
            p.move(to: CGPoint(x: CGFloat(a) * Pile.binW, y: 0))
            for i in a..<b {
                let d = CGFloat(min(i - a, b - 1 - i))
                let taper = min(1, (d + 0.5) / 4)
                p.addLine(to: CGPoint(x: (CGFloat(i) + 0.5) * Pile.binW, y: bins[i] * taper))
            }
            p.addLine(to: CGPoint(x: CGFloat(b) * Pile.binW, y: 0))
            p.closeSubpath()
        }
        node.path = p
    }
}
