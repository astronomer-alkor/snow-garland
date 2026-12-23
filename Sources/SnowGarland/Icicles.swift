import AppKit
import SpriteKit

/// A row of icicles hanging from a horizontal edge (under the menu bar or the bottom of a window).
/// They grow slowly, occasionally drip, and snap off when the window moves.
/// Node-local coords: x in 0...width along the edge, y = 0 at the edge, icicles hang down.
final class IcicleRow {
    let node = SKNode()
    private let shape = SKShapeNode()
    private let shine = SKShapeNode()
    private struct Icicle { let x: CGFloat; let maxLen: CGFloat; let w: CGFloat; var len: CGFloat; var dripIn: CGFloat }
    private var icicles: [Icicle] = []
    private(set) var width: CGFloat
    private var visible: [Span] = []
    private var redrawTimer: CGFloat = 0
    private let growTime: CGFloat

    init(width: CGFloat, maxLength: CGFloat = 24, growTime: CGFloat = 240) {
        self.width = width
        self.growTime = growTime
        var x = CGFloat.random(in: 6...20)
        while x < width - 6 {
            let long = Int.random(in: 0..<6) == 0
            let maxLen = long ? CGFloat.random(in: maxLength * 0.8...maxLength) : CGFloat.random(in: 4...(maxLength * 0.55))
            icicles.append(Icicle(x: x, maxLen: maxLen, w: 2.5 + maxLen * 0.17, len: 0, dripIn: .random(in: 8...40)))
            x += CGFloat.random(in: 9...30)
        }
        shape.fillColor = NSColor(calibratedRed: 0.86, green: 0.94, blue: 1.0, alpha: 0.82)
        shape.strokeColor = NSColor(calibratedRed: 0.95, green: 0.98, blue: 1.0, alpha: 0.9)
        shape.lineWidth = 0.6
        shape.isAntialiased = true
        shine.strokeColor = NSColor(calibratedWhite: 1, alpha: 0.85)
        shine.lineWidth = 0.8
        node.addChild(shape)
        node.addChild(shine)
        node.stackChildrenInOrder()
        node.zPosition = 5.5
    }

    /// Only parts of the edge that are not covered by other windows show icicles.
    func setVisible(_ v: [Span]) {
        visible = v
        redraw()
    }

    /// Icicles break off and fall (window moved/resized/closed); returns their tips for falling shards.
    func snapAll() -> [(CGPoint, CGFloat)] {
        var out: [(CGPoint, CGFloat)] = []
        for i in icicles.indices where icicles[i].len > 3 && isShown(icicles[i].x) {
            out.append((CGPoint(x: icicles[i].x, y: -icicles[i].len / 2), icicles[i].len))
            icicles[i].len = 0
        }
        redraw()
        return out
    }

    private func isShown(_ x: CGFloat) -> Bool { visible.contains { x >= $0.lo && x <= $0.hi } }

    /// Grows icicles; returns local points where a drop falls this frame.
    func update(dt: CGFloat) -> [CGPoint] {
        var drops: [CGPoint] = []
        var grew = false
        for i in icicles.indices {
            if icicles[i].len < icicles[i].maxLen {
                icicles[i].len = min(icicles[i].maxLen, icicles[i].len + icicles[i].maxLen * dt / growTime)
                grew = true
            }
            if icicles[i].len > 6 {
                icicles[i].dripIn -= dt
                if icicles[i].dripIn <= 0 {
                    icicles[i].dripIn = .random(in: 15...60)
                    if isShown(icicles[i].x) { drops.append(CGPoint(x: icicles[i].x, y: -icicles[i].len)) }
                }
            }
        }
        redrawTimer += dt
        if grew && redrawTimer > 1 { redrawTimer = 0; redraw() }
        return drops
    }

    private func redraw() {
        let p = CGMutablePath(), hl = CGMutablePath()
        for ic in icicles where ic.len > 0.8 && isShown(ic.x) {
            let w = ic.w * min(1, 0.4 + ic.len / ic.maxLen * 0.6)
            // Tapered, slightly wavy cone.
            p.move(to: CGPoint(x: ic.x - w / 2, y: 0))
            p.addQuadCurve(to: CGPoint(x: ic.x, y: -ic.len), control: CGPoint(x: ic.x - w * 0.25, y: -ic.len * 0.55))
            p.addQuadCurve(to: CGPoint(x: ic.x + w / 2, y: 0), control: CGPoint(x: ic.x + w * 0.3, y: -ic.len * 0.5))
            p.closeSubpath()
            hl.move(to: CGPoint(x: ic.x - w * 0.18, y: -1))
            hl.addLine(to: CGPoint(x: ic.x - w * 0.08, y: -ic.len * 0.6))
        }
        shape.path = p
        shine.path = hl
    }
}
