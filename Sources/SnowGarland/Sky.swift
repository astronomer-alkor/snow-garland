import AppKit
import SpriteKit

/// Night sky drawn on the desktop: above the wallpaper, below desktop icons and every window.
/// Twinkling stars, occasional shooting stars and a northern-lights shader.
final class SkyOverlay {
    let window: NSWindow
    let view: SKView
    let scene: SkyScene

    init(screen: NSScreen) {
        window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.setFrame(screen.frame, display: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        Overlay.applySpaces(to: window, sticky: Settings.shared.stickySpaces)
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none

        view = SKView(frame: CGRect(origin: .zero, size: screen.frame.size))
        view.allowsTransparency = true
        view.preferredFramesPerSecond = 24 // slow motion; saves power
        view.ignoresSiblingOrder = true
        view.autoresizingMask = [.width, .height]
        window.contentView = view
        scene = SkyScene(size: screen.frame.size, menuBarHeight: max(0, screen.frame.maxY - screen.visibleFrame.maxY))
        view.presentScene(scene)
    }

    var shown = false

    func setShown(_ s: Bool) {
        guard s != shown else { return }
        shown = s
        view.isPaused = !s
        if s { window.orderFront(nil) } else { window.orderOut(nil) }
    }

    func followActiveSpace() {
        if shown { window.orderFront(nil) }
    }

    func close() {
        view.isPaused = true
        view.presentScene(nil)
        window.orderOut(nil)
        window.close()
    }
}

final class SkyScene: SKScene {
    private var shootingTimer: CGFloat = .random(in: 8...25)
    private var lastTime: TimeInterval = 0

    init(size: CGSize, menuBarHeight: CGFloat) {
        super.init(size: size)
        backgroundColor = .clear
        scaleMode = .resizeFill

        // Dusky tint so stars and aurora read over a bright wallpaper.
        let tint = SKSpriteNode(texture: SkyScene.tintTexture, size: CGSize(width: size.width, height: size.height * 0.75))
        tint.anchorPoint = CGPoint(x: 0, y: 1)
        tint.position = CGPoint(x: 0, y: size.height)
        tint.zPosition = 0
        addChild(tint)

        // Northern lights across the upper part of the screen.
        let aurora = SKSpriteNode(color: .white, size: CGSize(width: size.width, height: size.height * 0.62))
        aurora.anchorPoint = CGPoint(x: 0, y: 1)
        aurora.position = CGPoint(x: 0, y: size.height - menuBarHeight)
        aurora.zPosition = 2
        aurora.shader = SkyScene.auroraShader
        addChild(aurora)

        // Stars.
        let count = Int(size.width * size.height / 9000)
        for _ in 0..<count {
            let d = CGFloat.random(in: 0.8...2.4) * (Int.random(in: 0..<12) == 0 ? 1.6 : 1)
            let s = SKSpriteNode(texture: Tex.glow, size: CGSize(width: d * 2.2, height: d * 2.2))
            let yFrac = pow(CGFloat.random(in: 0...1), 0.7) // denser towards the top
            s.position = CGPoint(x: .random(in: 0...size.width), y: size.height - menuBarHeight - yFrac * size.height * 0.6)
            s.alpha = .random(in: 0.35...0.95)
            s.color = [NSColor.white, NSColor(calibratedRed: 0.8, green: 0.88, blue: 1, alpha: 1),
                       NSColor(calibratedRed: 1, green: 0.95, blue: 0.85, alpha: 1)].randomElement()!
            s.colorBlendFactor = 1
            s.zPosition = 1
            let lo = s.alpha * .random(in: 0.25...0.6)
            s.run(.sequence([.wait(forDuration: .random(in: 0...3)), .repeatForever(.sequence([
                .fadeAlpha(to: lo, duration: .random(in: 0.8...2.5)),
                .fadeAlpha(to: s.alpha, duration: .random(in: 0.8...2.5)),
            ]))]))
            addChild(s)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func update(_ currentTime: TimeInterval) {
        var dt = CGFloat(currentTime - lastTime)
        lastTime = currentTime
        if dt <= 0 || dt > 0.2 { dt = 1.0 / 24 }
        shootingTimer -= dt
        if shootingTimer <= 0 {
            shootingTimer = .random(in: 20...60)
            shootingStar()
        }
    }

    private func shootingStar() {
        let start = CGPoint(x: .random(in: size.width * 0.1...size.width * 0.9), y: .random(in: size.height * 0.6...size.height * 0.92))
        let dir: CGFloat = Bool.random() ? 1 : -1
        let len = CGFloat.random(in: 160...320)
        let streak = SKSpriteNode(texture: SkyScene.streakTexture, size: CGSize(width: 90, height: 3))
        streak.anchorPoint = CGPoint(x: 1, y: 0.5)
        streak.zRotation = dir > 0 ? -0.45 : .pi + 0.45
        streak.position = start
        streak.zPosition = 3
        streak.alpha = 0
        addChild(streak)
        let move = SKAction.moveBy(x: dir * len * cos(0.45), y: -len * sin(0.45), duration: 0.7)
        move.timingMode = .easeIn
        streak.run(.sequence([.group([move, .sequence([.fadeIn(withDuration: 0.1), .wait(forDuration: 0.35), .fadeOut(withDuration: 0.25)])]),
                              .removeFromParent()]))
    }

    // MARK: Assets

    static let tintTexture: SKTexture = drawTexture(size: CGSize(width: 8, height: 256), scale: 1) { c in
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
            CGColor(red: 0.02, green: 0.04, blue: 0.12, alpha: 0),
            CGColor(red: 0.02, green: 0.04, blue: 0.12, alpha: 0.35),
            CGColor(red: 0.01, green: 0.02, blue: 0.08, alpha: 0.6),
        ] as CFArray, locations: [0, 0.5, 1])!
        c.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: 256), options: [])
    }

    static let streakTexture: SKTexture = drawTexture(size: CGSize(width: 90, height: 3), scale: 2) { c in
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
            CGColor(red: 1, green: 1, blue: 1, alpha: 0), CGColor(red: 1, green: 1, blue: 1, alpha: 0.95),
        ] as CFArray, locations: [0, 1])!
        c.drawLinearGradient(g, start: .zero, end: CGPoint(x: 90, y: 0), options: [])
    }

    static let auroraShader: SKShader = {
        let src = """
        float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
        float noise(vec2 p) {
            vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
            float a = hash(i), b = hash(i + vec2(1.0, 0.0)), c = hash(i + vec2(0.0, 1.0)), d = hash(i + vec2(1.0, 1.0));
            return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
        }
        float curtain(vec2 uv, float t, float seed, float base, float amp) {
            float x = uv.x;
            float line = base + amp * (0.6 * sin(x * 2.3 + t * 0.7 + seed) + 0.4 * sin(x * 5.1 - t * 0.45 + seed * 2.0))
                       + 0.06 * (noise(vec2(x * 3.0 + seed, t * 0.25)) - 0.5);
            float h = uv.y - line;
            if (h < 0.0) { return 0.0; }
            float rays = 0.45 + 0.55 * noise(vec2(x * 90.0 + seed * 13.0, t * 0.5));
            float fade = exp(-h * 4.5);
            float edge = smoothstep(0.0, 0.05, h);
            float pulse = 0.75 + 0.25 * sin(t * 0.6 + x * 4.0 + seed);
            return edge * fade * rays * pulse;
        }
        void main() {
            vec2 uv = v_tex_coord;
            float t = u_time * 0.35;
            float c1 = curtain(uv, t, 0.0, 0.30, 0.10);
            float c2 = curtain(uv, t * 1.2, 4.0, 0.48, 0.07) * 0.65;
            vec3 green = vec3(0.25, 1.0, 0.55);
            vec3 teal = vec3(0.2, 0.85, 0.9);
            vec3 violet = vec3(0.7, 0.35, 1.0);
            vec3 col = mix(mix(green, teal, smoothstep(0.2, 0.8, uv.x)), violet, smoothstep(0.45, 0.95, uv.y));
            float a = clamp((c1 + c2) * u_strength, 0.0, 0.85);
            a *= (1.0 - smoothstep(0.8, 1.0, uv.y)) * smoothstep(0.0, 0.08, uv.x) * (1.0 - smoothstep(0.92, 1.0, uv.x));
            gl_FragColor = vec4(col * a, a);
        }
        """
        let s = SKShader(source: src)
        s.uniforms = [SKUniform(name: "u_strength", float: 0.6)]
        return s
    }()
}
