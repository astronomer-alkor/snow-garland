import AppKit
import ApplicationServices

/// Finds the Dock's visible bar, so that the drift stays low under the icons.
/// With Accessibility permission the exact frame is read from the Dock; without it the width is
/// estimated from Dock preferences (icon size and number of icons).
enum DockInfo {
    /// The Dock bar on `screen`, Cocoa global coords, or nil (hidden / side / other screen).
    static func rect(on screen: NSScreen) -> CGRect? {
        let prefs = UserDefaults(suiteName: "com.apple.dock")
        if prefs?.bool(forKey: "autohide") == true { return nil }
        if let o = prefs?.string(forKey: "orientation"), o != "bottom" { return nil }
        let reserved = screen.visibleFrame.minY - screen.frame.minY
        guard reserved > 20 else { return nil } // the Dock isn't on this screen

        if AXIsProcessTrusted(), let r = axRect(), screen.frame.intersects(r) { return r }
        return estimate(screen: screen, reserved: reserved, prefs: prefs)
    }

    private static func estimate(screen: NSScreen, reserved: CGFloat, prefs: UserDefaults?) -> CGRect {
        var tile = CGFloat(prefs?.double(forKey: "tilesize") ?? 0)
        if tile < 16 { tile = 48 }
        let persistent = prefs?.array(forKey: "persistent-apps") as? [[String: Any]] ?? []
        let pinned = Set(persistent.compactMap { ($0["tile-data"] as? [String: Any])?["bundle-identifier"] as? String })
        let running = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.bundleIdentifier != "com.apple.finder"
                && !pinned.contains($0.bundleIdentifier ?? "")
        }.count
        let showRecents = prefs?.object(forKey: "show-recents") as? Bool ?? true
        let recents = showRecents ? min(3, (prefs?.array(forKey: "recent-apps") ?? []).count) : 0
        let others = (prefs?.array(forKey: "persistent-others") ?? []).count
        let icons = 1 + persistent.count + running + recents + others + 1 // Finder … Trash
        let separators = 1 + (running + recents > 0 ? 1 : 0)
        let width = min(screen.frame.width - 8, CGFloat(icons) * tile + CGFloat(separators) * 14 + 16)
        let height = min(reserved - 2, tile + 10)
        return CGRect(x: screen.frame.midX - width / 2, y: screen.frame.minY + 2, width: width, height: height)
    }

    private static func axRect() -> CGRect? {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first
        else { return nil }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        var children: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXChildrenAttribute as CFString, &children) == .success,
              let list = children as? [AXUIElement] else { return nil }
        for el in list {
            var role: CFTypeRef?
            AXUIElementCopyAttributeValue(el, kAXRoleAttribute as CFString, &role)
            guard (role as? String) == kAXListRole as String else { continue }
            var posV: CFTypeRef?, sizeV: CFTypeRef?
            guard AXUIElementCopyAttributeValue(el, kAXPositionAttribute as CFString, &posV) == .success,
                  AXUIElementCopyAttributeValue(el, kAXSizeAttribute as CFString, &sizeV) == .success
            else { continue }
            var pos = CGPoint.zero, size = CGSize.zero
            AXValueGetValue(posV as! AXValue, .cgPoint, &pos)
            AXValueGetValue(sizeV as! AXValue, .cgSize, &size)
            let primaryH = NSScreen.screens.first?.frame.height ?? 0
            return CGRect(x: pos.x, y: primaryH - pos.y - size.height, width: size.width, height: size.height)
        }
        return nil
    }
}
