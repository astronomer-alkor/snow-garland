import AppKit
import SpriteKit

// MARK: - Language

/// Menu text: Russian when the system language is Russian, English otherwise.
func L(_ en: String, _ ru: String) -> String { isRussian ? ru : en }
private let isRussian = Locale.preferredLanguages.first?.hasPrefix("ru") ?? false

// MARK: - Settings

final class Settings {
    static let shared = Settings()
    private let d = UserDefaults.standard

    private init() {
        d.register(defaults: [
            "snow": true, "garlands": true, "menuGarland": true, "intensity": 1, "paused": false,
            "windowSnow": 1, "wind": 0, "sweep": true, "garlandWave": false, "plowAuto": true,
            "stickySpaces": false, "santa": true, "frost": true, "icicles": true, "snowman": true, "sky": 1, "newYear": true,
        ])
    }

    var snow: Bool { get { d.bool(forKey: "snow") } set { d.set(newValue, forKey: "snow") } }
    var garlands: Bool { get { d.bool(forKey: "garlands") } set { d.set(newValue, forKey: "garlands") } }
    var menuGarland: Bool { get { d.bool(forKey: "menuGarland") } set { d.set(newValue, forKey: "menuGarland") } }
    /// 0 = light, 1 = medium, 2 = heavy
    var intensity: Int { get { d.integer(forKey: "intensity") } set { d.set(newValue, forKey: "intensity") } }
    var paused: Bool { get { d.bool(forKey: "paused") } set { d.set(newValue, forKey: "paused") } }
    /// Snow on window tops: 0 = none, 1 = small, 2 = normal
    var windowSnow: Int { get { d.integer(forKey: "windowSnow") } set { d.set(newValue, forKey: "windowSnow") } }
    /// 0 = natural, 1 = calm, 2 = left, 3 = right
    var wind: Int { get { d.integer(forKey: "wind") } set { d.set(newValue, forKey: "wind") } }
    var sweep: Bool { get { d.bool(forKey: "sweep") } set { d.set(newValue, forKey: "sweep") } }
    /// Overlay on all Spaces at once (instant on Space switch; blanks Mission Control thumbnails).
    var stickySpaces: Bool { get { d.bool(forKey: "stickySpaces") } set { d.set(newValue, forKey: "stickySpaces") } }
    var santa: Bool { get { d.bool(forKey: "santa") } set { d.set(newValue, forKey: "santa") } }
    var frost: Bool { get { d.bool(forKey: "frost") } set { d.set(newValue, forKey: "frost") } }
    var icicles: Bool { get { d.bool(forKey: "icicles") } set { d.set(newValue, forKey: "icicles") } }
    var snowman: Bool { get { d.bool(forKey: "snowman") } set { d.set(newValue, forKey: "snowman") } }
    /// Night sky with aurora: 0 = off, 1 = at night (17:00–8:00), 2 = always
    var sky: Int { get { d.integer(forKey: "sky") } set { d.set(newValue, forKey: "sky") } }
    /// Countdown in the menu bar on December 31 and fireworks at midnight.
    var newYear: Bool { get { d.bool(forKey: "newYear") } set { d.set(newValue, forKey: "newYear") } }
    var plowAuto: Bool { get { d.bool(forKey: "plowAuto") } set { d.set(newValue, forKey: "plowAuto") } }
    var garlandWave: Bool { get { d.bool(forKey: "garlandWave") } set { d.set(newValue, forKey: "garlandWave") } }
}

// MARK: - Window tracking

struct WinInfo {
    let id: CGWindowID
    let pid: pid_t
    /// Cocoa global coordinates (bottom-left origin of the primary screen).
    let rect: CGRect
}

enum WindowTracker {
    private static let ignoredOwners: Set<String> = ["Window Server", "Dock", "WindowManager", "Control Center", "Notification Center"]

    /// Visible normal-level windows, front to back. Uses only window bounds/owner info,
    /// which macOS provides without Screen Recording permission.
    static func snapshot() -> [WinInfo] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] else { return [] }
        let me = getpid()
        let primaryH = NSScreen.screens.first?.frame.height ?? 0
        var out: [WinInfo] = []
        out.reserveCapacity(list.count)
        for w in list {
            guard (w[kCGWindowLayer as String] as? Int) == 0,
                  let pid = w[kCGWindowOwnerPID as String] as? pid_t, pid != me,
                  let num = w[kCGWindowNumber as String] as? CGWindowID,
                  let bd = w[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: bd as CFDictionary)
            else { continue }
            if let a = w[kCGWindowAlpha as String] as? Double, a < 0.05 { continue }
            if let owner = w[kCGWindowOwnerName as String] as? String, ignoredOwners.contains(owner) { continue }
            if r.width < 120 || r.height < 60 { continue }
            let cocoa = CGRect(x: r.minX, y: primaryH - r.maxY, width: r.width, height: r.height)
            out.append(WinInfo(id: num, pid: pid, rect: cocoa))
        }
        return out
    }
}

// MARK: - Textures

enum Tex {
    static func radial(size: Int, stops: [(CGFloat, CGFloat)]) -> SKTexture {
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let colors = stops.map { CGColor(red: 1, green: 1, blue: 1, alpha: $0.1) } as CFArray
        let locs = stops.map { $0.0 }
        let g = CGGradient(colorsSpace: cs, colors: colors, locations: locs)!
        let c = CGPoint(x: CGFloat(size) / 2, y: CGFloat(size) / 2)
        ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: CGFloat(size) / 2, options: [])
        return SKTexture(cgImage: ctx.makeImage()!)
    }

    static let flake = radial(size: 32, stops: [(0, 1), (0.45, 0.85), (1, 0)])
    static let glow = radial(size: 64, stops: [(0, 0.85), (0.18, 0.5), (0.5, 0.12), (1, 0)])
    static let spark = radial(size: 32, stops: [(0, 1), (0.25, 0.95), (0.5, 0.35), (1, 0)])
    static let bulb = radial(size: 16, stops: [(0, 1), (0.7, 1), (1, 0)])
}

extension SKNode {
    /// The views ignore sibling order (it is faster), so parts of one drawing need explicit depths.
    func stackChildrenInOrder() {
        for (i, c) in children.enumerated() { c.zPosition = 0.001 * CGFloat(i + 1) }
    }
}

// MARK: - Interval helpers

typealias Span = (lo: CGFloat, hi: CGFloat)

func subtract(_ spans: [Span], _ cut: Span) -> [Span] {
    var out: [Span] = []
    for s in spans {
        if cut.hi <= s.lo || cut.lo >= s.hi { out.append(s); continue }
        if cut.lo > s.lo { out.append((s.lo, cut.lo)) }
        if cut.hi < s.hi { out.append((cut.hi, s.hi)) }
    }
    return out
}
