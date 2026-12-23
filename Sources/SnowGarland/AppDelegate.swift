import AppKit
import ApplicationServices
import ServiceManagement
import SpriteKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = Settings.shared
    private var overlays: [Overlay] = []
    private var statusItem: NSStatusItem!
    private var timer: Timer?
    private var pollCount = 0
    private var lastDragPoll: TimeInterval = 0
    private var dragging = false
    private var lastYear = NewYear.year(Date())
    private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let pauseItem = NSMenuItem(title: L("Pause", "Пауза"), action: #selector(togglePause), keyEquivalent: "p")
    private let snowItem = NSMenuItem(title: L("Snow", "Снег"), action: #selector(toggleSnow), keyEquivalent: "")
    private let sweepItem = NSMenuItem(title: L("Brush snow off with the cursor", "Смахивать снег курсором"), action: #selector(toggleSweep), keyEquivalent: "")
    private let garlandItem = NSMenuItem(title: L("Lights on windows", "Гирлянды на окнах"), action: #selector(toggleGarlands), keyEquivalent: "")
    private let menuGarlandItem = NSMenuItem(title: L("Lights under the menu bar", "Гирлянда под строкой меню"), action: #selector(toggleMenuGarland), keyEquivalent: "")
    private let plowAutoItem = NSMenuItem(title: L("Come every 5 minutes", "Приезжать каждые 5 минут"), action: #selector(togglePlowAuto), keyEquivalent: "")
    private let santaItem = NSMenuItem(title: L("Santa flies by now and then", "Иногда пролетает Дед Мороз"), action: #selector(toggleSanta), keyEquivalent: "")
    private let frostItem = NSMenuItem(title: L("Frost in the corners when the mouse is idle", "Иней по углам, когда мышь не трогают"), action: #selector(toggleFrost), keyEquivalent: "")
    private let iciclesItem = NSMenuItem(title: L("Icicles", "Сосульки"), action: #selector(toggleIcicles), keyEquivalent: "")
    private let fireworksItem = NSMenuItem(title: "", action: #selector(toggleFireworks), keyEquivalent: "")
    private let newYearItem = NSMenuItem(title: L("Countdown and fireworks on New Year's Eve", "Отсчёт и салют в новогоднюю ночь"), action: #selector(toggleNewYear), keyEquivalent: "")
    private let snowmanItem = NSMenuItem(title: L("Snowmen", "Снеговики"), action: #selector(toggleSnowman), keyEquivalent: "")
    private var skyItems: [NSMenuItem] = []
    private let dockAccessItem = NSMenuItem(title: L("Find the Dock more precisely (Accessibility)…", "Точнее находить Dock (Универсальный доступ)…"), action: #selector(requestAccessibility), keyEquivalent: "")
    private let stickyItem = NSMenuItem(title: L("Keep snow visible while switching Spaces", "Не прятать снег при смене рабочего стола"), action: #selector(toggleSticky), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: L("Launch at login", "Запускать при входе"), action: #selector(toggleLogin), keyEquivalent: "")
    private var intensityItems: [NSMenuItem] = []
    private var windItems: [NSMenuItem] = []
    private var windowSnowItems: [NSMenuItem] = []
    private var garlandModeItems: [NSMenuItem] = []

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.accessory)
        buildMenu()
        rebuildOverlays()

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        nc.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            self?.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            self?.applySettings()
            self?.refreshMenu()
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification,
                                                          object: nil, queue: .main) { [weak self] _ in
            self?.spaceChanged()
        }
        updateRunState()
    }

    private func spaceChanged() {
        overlays.forEach { $0.followActiveSpace() }
        if !settings.paused { poll() }
    }

    /// While a mouse button is held (e.g. dragging a window), re-read window positions every frame
    /// (up to 60/s) and render at 60 fps, so piles and garlands follow the window without lag.
    /// Window drags are performed by the WindowServer, so the dragged app's events can't be relied on;
    /// instead every rendered frame checks the global button state, which is cheap and needs no permission.
    private func startDragTracking() {
        for o in overlays {
            o.scene.onFrame = { [weak self] in self?.frameTick() }
        }
    }

    private func frameTick() {
        guard !settings.paused else { return }
        let down = NSEvent.pressedMouseButtons & 1 != 0
        if !down {
            if dragging { setDragging(false); poll() }
            return
        }
        setDragging(true)
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastDragPoll >= 1.0 / 62 else { return } // several overlays share one poll per frame
        lastDragPoll = now
        poll(windowsOnly: true)
    }

    private func setDragging(_ d: Bool) {
        guard d != dragging else { return }
        dragging = d
        updateFrameRate()
    }

    private func updateFrameRate() {
        for o in overlays {
            let fps = dragging || o.scene.fireworksRunning ? 60 : (lowPower ? 20 : 30)
            if o.view.preferredFramesPerSecond != fps { o.view.preferredFramesPerSecond = fps }
        }
    }

    // MARK: New Year

    private var fireworksRunning: Bool { overlays.contains { $0.scene.fireworksRunning } }

    /// Called four times a second: the countdown in the menu bar, then fireworks for a minute at midnight.
    private func checkNewYear() {
        let now = Date(), year = NewYear.year(now)
        // Not if the Mac was asleep at midnight and woke up later.
        if year == lastYear + 1, settings.newYear, NewYear.sinceStart(now) < 60 { startFireworks(duration: 60) }
        lastYear = year
        let title = settings.newYear ? NewYear.countdown(now).map { " " + $0 } ?? "" : ""
        if statusItem.button?.title != title { statusItem.button?.title = title }
        updateFrameRate()
    }

    private func startFireworks(duration: CGFloat) {
        let year = NewYear.yearToShow(Date())
        overlays.filter { !$0.suspended }.forEach { $0.scene.startFireworks(year: year, duration: duration) }
        updateFrameRate()
    }

    // MARK: Overlays

    @objc private func screensChanged() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.rebuildOverlays() }
    }

    private func rebuildOverlays() {
        overlays.forEach { $0.close() }
        var frames = Set<String>()
        // Some setups report duplicate screens with identical frames; one overlay per frame is enough.
        let screens = NSScreen.screens.filter { frames.insert(NSStringFromRect($0.frame)).inserted }
        overlays = screens.map { Overlay(screen: $0) }
        pollCount = 0
        applySettings()
        startDragTracking()
        updateRunState()
    }

    private func applySettings() {
        let pileHeights: [CGFloat] = [0, 6, 12]
        for o in overlays {
            o.scene.snowEnabled = settings.snow
            o.scene.garlandsEnabled = settings.garlands
            o.scene.menuGarlandEnabled = settings.menuGarland
            o.scene.intensity = settings.intensity
            o.scene.windMode = settings.wind
            o.scene.sweepEnabled = settings.sweep
            o.scene.garlandWave = settings.garlandWave
            o.scene.plowAuto = settings.plowAuto
            o.scene.santaEnabled = settings.santa
            o.scene.frostEnabled = settings.frost
            o.scene.iciclesEnabled = settings.icicles
            o.scene.snowmanEnabled = settings.snowman
            o.scene.windowPileMax = pileHeights[max(0, min(2, settings.windowSnow))]
            // Low Power Mode: lighter snow and a lower frame rate instead of stopping.
            o.scene.lowPower = lowPower
        }
        updateFrameRate()
    }

    private func updateRunState() {
        if settings.paused {
            timer?.invalidate()
            timer = nil
            statusItem.button?.title = ""
            overlays.forEach { $0.setSuspended(true) }
        } else {
            if timer == nil {
                let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
                    self?.poll()
                    self?.checkNewYear()
                }
                t.tolerance = 0.05
                RunLoop.main.add(t, forMode: .common)
                timer = t
            }
            poll()
        }
        refreshMenu()
    }

    private func poll(windowsOnly: Bool = false) {
        let wins = WindowTracker.snapshot()
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let checkDock = !windowsOnly && pollCount % 8 == 0 // every ~2 s
        if !windowsOnly { pollCount += 1 }
        for o in overlays {
            let sf = o.screen.frame
            let fullscreen = wins.contains { w in
                w.pid == front && abs(w.rect.minX - sf.minX) < 2 && abs(w.rect.minY - sf.minY) < 2
                    && abs(w.rect.width - sf.width) < 2 && abs(w.rect.height - sf.height) < 2
            }
            o.setSuspended(fullscreen)
            if !fullscreen {
                if checkDock {
                    o.scene.setDock(DockInfo.rect(on: o.screen))
                }
                o.scene.apply(windows: wins)
                if !windowsOnly { o.sky.setShown(skyActive) }
            }
        }
    }

    private var skyActive: Bool {
        switch settings.sky {
        case 2: return true
        case 1:
            let h = Calendar.current.component(.hour, from: Date())
            return h >= 17 || h < 8
        default: return false
        }
    }

    // MARK: Menu

    private func submenu(_ title: String, _ names: [String], _ action: Selector, into store: inout [NSMenuItem]) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (i, name) in names.enumerated() {
            let it = NSMenuItem(title: name, action: action, keyEquivalent: "")
            it.target = self
            it.tag = i
            sub.addItem(it)
            store.append(it)
        }
        item.submenu = sub
        return item
    }

    private func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let img = NSImage(systemSymbolName: "snowflake", accessibilityDescription: L("Snow and lights", "Снег и гирлянды")) {
            img.isTemplate = true
            statusItem.button?.image = img
            statusItem.button?.imagePosition = .imageLeading
        } else {
            statusItem.button?.title = "❄"
        }

        let menu = NSMenu()
        menu.delegate = self
        statusLine.isEnabled = false
        menu.addItem(statusLine)
        pauseItem.target = self
        menu.addItem(pauseItem)
        menu.addItem(.separator())

        snowItem.target = self
        menu.addItem(snowItem)
        menu.addItem(submenu(L("Snowfall", "Сколько снега"), [L("Light", "Мало"), L("Medium", "Средне"), L("Heavy", "Много")], #selector(setIntensity(_:)), into: &intensityItems))
        menu.addItem(submenu(L("Wind", "Ветер"), [L("Changing", "Переменный"), L("None", "Нет"), L("To the left", "Влево"), L("To the right", "Вправо")], #selector(setWind(_:)), into: &windItems))
        menu.addItem(submenu(L("Snow on windows", "Снег на окнах"), [L("None", "Нет"), L("Thin", "Тонкий слой"), L("Thick", "Толстый слой")], #selector(setWindowSnow(_:)), into: &windowSnowItems))
        sweepItem.target = self
        menu.addItem(sweepItem)
        let clearAll = NSMenuItem(title: L("Clear all snow", "Убрать весь снег"), action: #selector(clearSnow), keyEquivalent: "")
        clearAll.target = self
        menu.addItem(clearAll)

        let plowMenu = NSMenu()
        let callNow = NSMenuItem(title: L("Call it now", "Вызвать сейчас"), action: #selector(callPlow), keyEquivalent: "")
        for it in [callNow, plowAutoItem] {
            it.target = self
            plowMenu.addItem(it)
        }
        let plowItem = NSMenuItem(title: L("Snowplow", "Трактор"), action: nil, keyEquivalent: "")
        plowItem.submenu = plowMenu
        menu.addItem(plowItem)
        menu.addItem(.separator())

        garlandItem.target = self
        menuGarlandItem.target = self
        menu.addItem(garlandItem)
        menu.addItem(menuGarlandItem)
        menu.addItem(submenu(L("Light mode", "Режим огоньков"), [L("Twinkle", "Мигают вразнобой"), L("Running light", "Бегут по очереди")], #selector(setGarlandMode(_:)), into: &garlandModeItems))
        menu.addItem(.separator())

        for it in [fireworksItem, newYearItem, santaItem, frostItem, iciclesItem, snowmanItem] { it.target = self }
        let callSanta = NSMenuItem(title: L("Call Santa", "Позвать Деда Мороза"), action: #selector(callSanta), keyEquivalent: "")
        callSanta.target = self
        menu.addItem(fireworksItem)
        menu.addItem(newYearItem)
        menu.addItem(callSanta)
        menu.addItem(santaItem)
        menu.addItem(frostItem)
        menu.addItem(iciclesItem)
        menu.addItem(snowmanItem)
        let hint = NSMenuItem(title: L("    Hold ⌥ and move the cursor along a drift", "    Зажмите ⌥ и ведите курсором по сугробу"), action: nil, keyEquivalent: "")
        hint.isEnabled = false
        menu.addItem(hint)
        menu.addItem(submenu(L("Stars and northern lights", "Звёздное небо и сияние"), [L("Off", "Выкл"), L("At night (17:00–8:00)", "Ночью (17:00–8:00)"), L("Always", "Всегда")], #selector(setSky(_:)), into: &skyItems))
        menu.addItem(.separator())

        stickyItem.target = self
        stickyItem.toolTip = L("Snow no longer disappears for a second when you swipe between Spaces, but the Space thumbnails in Mission Control show no windows", "Снег не пропадает на секунду при свайпе между рабочими столами, но на миниатюрах рабочих столов в Mission Control не видно окон")
        menu.addItem(stickyItem)
        let stickyHint = NSMenuItem(title: L("    Mission Control thumbnails will show no windows", "    миниатюры в Mission Control будут без окон"), action: nil, keyEquivalent: "")
        stickyHint.isEnabled = false
        menu.addItem(stickyHint)
        dockAccessItem.target = self
        menu.addItem(dockAccessItem)
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: L("Quit", "Выйти"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
        refreshMenu()
    }

    func menuNeedsUpdate(_ menu: NSMenu) { refreshMenu() }

    private func refreshMenu() {
        pauseItem.title = settings.paused ? L("Resume", "Продолжить") : L("Pause", "Пауза")
        snowItem.state = settings.snow ? .on : .off
        sweepItem.state = settings.sweep ? .on : .off
        garlandItem.state = settings.garlands ? .on : .off
        menuGarlandItem.state = settings.menuGarland ? .on : .off
        for it in intensityItems { it.state = it.tag == settings.intensity ? .on : .off }
        for it in windItems { it.state = it.tag == settings.wind ? .on : .off }
        for it in windowSnowItems { it.state = it.tag == settings.windowSnow ? .on : .off }
        for it in garlandModeItems { it.state = (it.tag == 1) == settings.garlandWave ? .on : .off }
        plowAutoItem.state = settings.plowAuto ? .on : .off
        santaItem.state = settings.santa ? .on : .off
        frostItem.state = settings.frost ? .on : .off
        iciclesItem.state = settings.icicles ? .on : .off
        fireworksItem.title = fireworksRunning ? L("Stop the fireworks", "Остановить салют") : L("Launch fireworks", "Запустить салют")
        fireworksItem.isHidden = settings.paused
        newYearItem.state = settings.newYear ? .on : .off
        snowmanItem.state = settings.snowman ? .on : .off
        for it in skyItems { it.state = it.tag == settings.sky ? .on : .off }
        dockAccessItem.isHidden = AXIsProcessTrusted()
        stickyItem.state = settings.stickySpaces ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        if settings.paused {
            statusLine.title = L("Paused", "На паузе")
        } else if !overlays.isEmpty && overlays.allSatisfy({ $0.suspended }) {
            statusLine.title = L("Paused: full-screen app", "Пауза: полноэкранное приложение")
        } else if lowPower {
            statusLine.title = L("Low Power Mode: lighter snow", "Режим энергосбережения: снега меньше")
        } else {
            statusLine.title = L("Snowing ❄", "Идёт снег ❄")
        }
        statusItem.button?.appearsDisabled = settings.paused
    }

    @objc private func togglePause() { settings.paused.toggle(); updateRunState() }
    @objc private func toggleSnow() { settings.snow.toggle(); applySettings(); refreshMenu() }
    @objc private func toggleSweep() { settings.sweep.toggle(); applySettings(); refreshMenu() }
    @objc private func toggleGarlands() { settings.garlands.toggle(); applySettings(); refreshMenu() }
    @objc private func toggleMenuGarland() { settings.menuGarland.toggle(); applySettings(); refreshMenu() }
    @objc private func setIntensity(_ sender: NSMenuItem) { settings.intensity = sender.tag; applySettings(); refreshMenu() }
    @objc private func setWind(_ sender: NSMenuItem) { settings.wind = sender.tag; applySettings(); refreshMenu() }
    @objc private func setWindowSnow(_ sender: NSMenuItem) { settings.windowSnow = sender.tag; applySettings(); refreshMenu() }
    @objc private func setGarlandMode(_ sender: NSMenuItem) { settings.garlandWave = sender.tag == 1; applySettings(); refreshMenu() }
    @objc private func callSanta() { overlays.filter { !$0.suspended }.forEach { $0.scene.callSanta() } }
    @objc private func toggleFireworks() {
        if fireworksRunning { overlays.forEach { $0.scene.stopFireworks() } } else { startFireworks(duration: 30) }
    }
    @objc private func toggleNewYear() { settings.newYear.toggle(); refreshMenu() }
    @objc private func toggleSanta() { settings.santa.toggle(); applySettings(); refreshMenu() }
    @objc private func toggleFrost() { settings.frost.toggle(); applySettings(); refreshMenu() }
    @objc private func toggleIcicles() { settings.icicles.toggle(); applySettings(); refreshMenu() }
    @objc private func toggleSnowman() { settings.snowman.toggle(); applySettings(); refreshMenu() }
    @objc private func setSky(_ sender: NSMenuItem) { settings.sky = sender.tag; poll(); refreshMenu() }
    @objc private func callPlow() { overlays.filter { !$0.suspended }.forEach { $0.scene.callPlow() } }
    @objc private func togglePlowAuto() { settings.plowAuto.toggle(); applySettings(); refreshMenu() }

    @objc private func clearSnow() { overlays.forEach { $0.scene.clearAllSnow() } }

    @objc private func requestAccessibility() {
        // Shows the system prompt; the user grants it in System Settings themselves.
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    @objc private func toggleSticky() {
        settings.stickySpaces.toggle()
        overlays.forEach { $0.setSticky(settings.stickySpaces) }
        refreshMenu()
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let a = NSAlert()
            a.messageText = L("Could not change launch at login", "Не удалось изменить автозапуск")
            a.informativeText = "\(error.localizedDescription)\n\n" + L("You can add it by hand: System Settings → General → Login Items.", "Можно добавить вручную: Системные настройки → Основные → Объекты входа.")
            NSApp.activate(ignoringOtherApps: true)
            a.runModal()
        }
        refreshMenu()
    }
}
