import AppKit
import SpriteKit

/// The transparent, click-through window with the snow, one per screen.
final class Overlay {
    let screen: NSScreen
    let window: NSWindow
    let view: SKView
    let scene: SnowScene
    let sky: SkyOverlay
    private(set) var suspended = false

    init(screen: NSScreen) {
        self.screen = screen
        let frame = screen.frame
        window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.setFrame(frame, display: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = .statusBar // above normal & floating windows and the Dock, below menus
        Overlay.applySpaces(to: window, sticky: Settings.shared.stickySpaces)
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.animationBehavior = .none

        view = SKView(frame: CGRect(origin: .zero, size: frame.size))
        view.allowsTransparency = true
        view.preferredFramesPerSecond = 30
        view.ignoresSiblingOrder = true
        view.autoresizingMask = [.width, .height]
        window.contentView = view

        scene = SnowScene(screen: screen)
        view.presentScene(scene)
        window.orderFrontRegardless()
        sky = SkyOverlay(screen: screen)
    }

    /// Sticky (.canJoinAllSpaces): the snow is already there while swiping between Spaces, but Mission
    /// Control clones sticky windows into every Space and the clone of a screen-sized overlay blanks the
    /// Spaces-bar thumbnails. Non-sticky: the window lives in one Space and is moved to the active one
    /// after each switch (macOS reports it only when the slide animation ends, ~1 s).
    static func applySpaces(to w: NSWindow, sticky: Bool) {
        w.collectionBehavior = [sticky ? .canJoinAllSpaces : .moveToActiveSpace, .transient, .ignoresCycle, .fullScreenNone]
    }

    func setSticky(_ sticky: Bool) {
        Overlay.applySpaces(to: window, sticky: sticky)
        Overlay.applySpaces(to: sky.window, sticky: sticky)
        followActiveSpace()
    }

    /// Bring the overlay (and the sky) into the Space that just became active.
    func followActiveSpace() {
        guard !suspended else { return }
        window.orderFrontRegardless()
        sky.followActiveSpace()
    }

    func setSuspended(_ s: Bool) {
        guard s != suspended else { return }
        suspended = s
        view.isPaused = s
        if s { window.orderOut(nil); sky.setShown(false) } else { window.orderFrontRegardless() }
    }

    func close() {
        sky.close()
        view.isPaused = true
        view.presentScene(nil)
        window.orderOut(nil)
        window.close()
    }
}
