import AppKit
import OddlyTownCore

/// The status-bar icon and its menu. The menu is rebuilt each time it opens,
/// so titles and checkmarks always reflect current state.
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private unowned let controller: AppController

    init(controller: AppController) {
        self.controller = controller
        super.init()
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "house.fill", accessibilityDescription: "Oddly Town")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "Oddly Town"
        }
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuild()
    }

    private func rebuild() {
        menu.removeAllItems()
        let settings = controller.model.settings

        let header = NSMenuItem(title: controller.statusLine, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(item(controller.isTownModeOpen ? "Back to Ambient Mode" : "Open Town Mode…", #selector(toggleTownMode)))
        menu.addItem(item("Town Status…", #selector(showStatus)))
        menu.addItem(.separator())

        menu.addItem(item(settings.townVisible ? "Hide Town" : "Show Town", #selector(toggleVisible)))
        menu.addItem(item(settings.animationsEnabled ? "Pause Animation" : "Resume Animation", #selector(toggleAnimations)))
        menu.addItem(item("Click-through", #selector(toggleClickThrough), on: settings.clickThrough))
        menu.addItem(item("Activity Tracking", #selector(toggleTracking), on: settings.activityTrackingEnabled))
        let login = LoginItem.state
        let loginEntry = item(login == .needsApproval ? "Open at Login (needs approval)…" : "Open at Login",
                              #selector(toggleOpenAtLogin), on: login == .on)
        loginEntry.isEnabled = login != .unavailable
        menu.addItem(loginEntry)
        menu.addItem(item("Reset Window Position", #selector(resetPosition)))
        menu.addItem(.separator())

        menu.addItem(item("Settings…", #selector(showSettings), key: ","))
        menu.addItem(item("Support Oddly Town on Ko-fi…", #selector(openSupportPage)))
        if controller.environment.isDeveloper {
            let developer = NSMenuItem(title: "Developer", action: nil, keyEquivalent: "")
            developer.submenu = developerMenu()
            menu.addItem(developer)
        }
        menu.addItem(.separator())
        menu.addItem(item("Quit Oddly Town", #selector(quit), key: "q"))
    }

    private func developerMenu() -> NSMenu {
        let sub = NSMenu()
        sub.autoenablesItems = false
        let demo = controller.demo
        sub.addItem(item("Capture Studio…", #selector(openCapture), on: controller.isCaptureStudioOpen))
        sub.addItem(item("Show Welcome…", #selector(showWelcome)))
        sub.addItem(item("Demo Mode (not saved)", #selector(toggleDemo), on: demo != nil))

        var items: [NSMenuItem] = []
        for level in 1...controller.engine.rules.maxLevel {
            items.append(item("Level \(level)", #selector(demoLevel(_:)), on: demo?.level == level, tag: level))
        }
        items.append(item("Theme: This Town", #selector(demoTheme(_:)), on: demo != nil && demo?.theme == nil, tag: -1))
        for (index, theme) in TownTheme.allCases.enumerated() {
            items.append(item("Theme: \(theme.displayName)", #selector(demoTheme(_:)), on: demo?.theme == theme, tag: index))
        }
        items.append(.separator())
        items.append(item("Time: Real Clock", #selector(demoPhase(_:)), on: demo != nil && demo?.phase == nil && demo?.cycling == false, tag: -1))
        for (index, phase) in DayPhase.allCases.enumerated() {
            items.append(item("Time: \(phase.rawValue.capitalized)", #selector(demoPhase(_:)),
                              on: demo?.cycling == false && demo?.phase == phase, tag: index))
        }
        items.append(item("Cycle Day & Night (5 s)", #selector(demoCycle), on: demo?.cycling == true))
        items.append(.separator())
        items.append(item("Season: Real Calendar", #selector(demoSeason(_:)), on: demo != nil && demo?.season == nil, tag: -1))
        for (index, season) in Season.allCases.enumerated() {
            items.append(item("Season: \(season.displayName)", #selector(demoSeason(_:)), on: demo?.season == season, tag: index))
        }
        items.append(item("Weather: Forecast", #selector(demoWeather(_:)), on: demo != nil && demo?.weather == nil, tag: -1))
        for (index, weather) in Weather.allCases.enumerated() {
            items.append(item("Weather: \(weather.displayName)", #selector(demoWeather(_:)), on: demo?.weather == weather, tag: index))
        }
        items.append(.separator())
        let activityFeatures: [(TownFeature, String)] = [
            (.workshop, "Development → Workshop"),
            (.artGarden, "Creative → Art Garden"),
            (.readingNook, "Productivity → Reading Nook"),
            (.festivalBunting, "Entertainment → Festival"),
        ]
        for (feature, title) in activityFeatures {
            let on = demo.map { controller.engine.levelFeatures(forLevel: $0.level).union($0.extras).contains(feature) } ?? false
            let entry = item(title, #selector(demoFeature(_:)), on: on)
            entry.representedObject = feature.rawValue
            items.append(entry)
        }
        items.append(.separator())
        let events: [(TownEventKind, String)] = [(.strayCat, "Event: Stray Cat"), (.traveler, "Event: Traveler"),
                                                 (.gathering, "Event: Gathering")]
        for (kind, title) in events {
            let entry = item(title, #selector(demoEvent(_:)))
            entry.representedObject = kind.rawValue
            items.append(entry)
        }
        items.append(.separator())
        let behaviours: [(ResidentActivity, String)] = [
            (.walking, "Residents: Stroll"), (.sitting, "Residents: Sit"), (.working, "Residents: Work"),
            (.socializing, "Residents: Chat"), (.reading, "Residents: Read"), (.admiringFlowers, "Residents: Admire Flowers"),
            (.celebrating, "Residents: Celebrate"), (.returningHome, "Residents: Go Home"),
            (.onOuting, "Residents: Go to the Theme Spot"),
        ]
        for (activity, title) in behaviours {
            let entry = item(title, #selector(demoBehaviour(_:)))
            entry.representedObject = activity.rawValue
            items.append(entry)
        }
        for entry in items {
            if !entry.isSeparatorItem { entry.isEnabled = demo != nil; entry.indentationLevel = 1 }
            sub.addItem(entry)
        }

        sub.addItem(.separator())
        let info = NSMenuItem(title: "Dev data folder · time ×\(Int(controller.environment.timeScale))", action: nil, keyEquivalent: "")
        info.isEnabled = false
        sub.addItem(info)
        sub.addItem(item("Grow +1 hour", #selector(devGrow)))
        for category in ActivityCategory.allCases where category != .other {
            let entry = item("Add 45 min \(category.displayName)", #selector(devActivity(_:)))
            entry.representedObject = category.rawValue
            sub.addItem(entry)
        }
        return sub
    }

    private func item(_ title: String, _ action: Selector, on: Bool? = nil, key: String = "", tag: Int = 0) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: key)
        entry.target = self
        entry.tag = tag
        if let on { entry.state = on ? .on : .off }
        return entry
    }

    // MARK: Actions

    @objc private func showStatus() { controller.showStatusWindow() }
    @objc private func toggleTownMode() {
        controller.isTownModeOpen ? controller.closeTownMode() : controller.openTownMode()
    }
    @objc private func showSettings() { controller.showSettingsWindow() }
    @objc private func showWelcome() { controller.showWelcome() }
    /// Opens the page in the browser; the app itself still sends nothing anywhere.
    @objc private func openSupportPage() { NSWorkspace.shared.open(AppLinks.support) }
    @objc private func toggleVisible() { controller.toggleVisible() }
    @objc private func toggleAnimations() { controller.toggleAnimations() }
    @objc private func toggleClickThrough() { controller.toggleClickThrough() }
    @objc private func toggleTracking() { controller.setTrackingEnabled(!controller.model.settings.activityTrackingEnabled) }
    @objc private func resetPosition() { controller.resetWindowPosition() }
    @objc private func toggleOpenAtLogin() {
        switch LoginItem.state {
        case .needsApproval: LoginItem.openSystemSettings()
        case .on: controller.setOpenAtLogin(false)
        case .off: controller.setOpenAtLogin(true)
        case .unavailable: break
        }
    }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func openCapture() { controller.openCaptureStudio() }
    @objc private func toggleDemo() { controller.setDemoMode(controller.demo == nil) }
    @objc private func demoLevel(_ sender: NSMenuItem) { controller.setDemoLevel(sender.tag) }
    @objc private func demoCycle() { controller.toggleDemoCycle() }

    @objc private func demoPhase(_ sender: NSMenuItem) {
        let phases = DayPhase.allCases
        controller.setDemoPhase(phases.indices.contains(sender.tag) ? phases[sender.tag] : nil)
    }

    @objc private func demoTheme(_ sender: NSMenuItem) {
        let themes = TownTheme.allCases
        controller.setDemoTheme(themes.indices.contains(sender.tag) ? themes[sender.tag] : nil)
    }

    @objc private func demoSeason(_ sender: NSMenuItem) {
        let seasons = Season.allCases
        controller.setDemoSeason(seasons.indices.contains(sender.tag) ? seasons[sender.tag] : nil)
    }

    @objc private func demoWeather(_ sender: NSMenuItem) {
        let all = Weather.allCases
        controller.setDemoWeather(all.indices.contains(sender.tag) ? all[sender.tag] : nil)
    }

    @objc private func demoFeature(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let feature = TownFeature(rawValue: raw) else { return }
        controller.toggleDemoFeature(feature)
    }

    @objc private func demoEvent(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let kind = TownEventKind(rawValue: raw) else { return }
        controller.demoTriggerEvent(kind)
    }

    @objc private func demoBehaviour(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let activity = ResidentActivity(rawValue: raw) else { return }
        controller.demoResidents(activity)
    }

    @objc private func devGrow() { controller.devAddGrowth(hours: 1) }

    @objc private func devActivity(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let category = ActivityCategory(rawValue: raw) else { return }
        controller.devAddActivity(category, minutes: 45)
    }
}
