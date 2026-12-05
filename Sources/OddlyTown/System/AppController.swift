import AppKit
import OddlyTownCore

/// Demo Mode state. Lives only in memory — never saved, never mixed into real progress.
/// Decoration changes made while demoing also stay here.
struct DemoState {
    var level: Int
    var phase: DayPhase?        // nil = follow the real clock
    var cycling = false
    var extras: Set<TownFeature> = []
    var decor: DecorLayout
    var season: Season?         // nil = follow the real calendar (and the Seasons setting)
    var weather: Weather?       // nil = the real forecast for this town
    var theme: TownTheme?       // nil = this town's own blocks; otherwise every block in this theme
}

/// Wires the pure core (growth, activity, behaviour, events, persistence) to the macOS
/// pieces (overlay, Town Mode window, menu bar, frontmost-app monitor).
/// Single owner of all side effects.
@MainActor
final class AppController: NSObject {
    let environment: AppEnvironment
    let model: AppModel
    let engine: GrowthEngine

    private let townStore: JSONFileStore<TownState>
    private let settingsStore: JSONFileStore<AppSettings>
    private let journalStore: JSONFileStore<Journal>
    private var state: TownState
    private var journal: Journal
    private var journalWatcher = JournalWatcher()
    /// Second click on the Ambient town within a few seconds shows the latest journal line.
    private var lastStatusClick: Date?
    private var classifier: ActivityClassifier
    private var accumulator = ActivityAccumulator()
    private let monitor = FrontmostAppMonitor()
    private let overlay: OverlayWindowController
    private let windows = WindowPresenter()
    private var menuBar: MenuBarController?
    private var townMode: TownModeWindowController?
    private var captureStudio: CaptureWindowController?
    private var selection: TownSelection?
    private var selectionTimer: Timer?

    private var events: EventScheduler
    private var eventRNG = SplitMix64(seed: UInt64(Date().timeIntervalSince1970))

    private var tickTimer: Timer?
    private var lastTick = Date()
    private var ticksSinceSave = 0
    private var lastSnapshot: TownSnapshot?
    private(set) var demo: DemoState?
    private var demoCycleTimer: Timer?

    /// No input for this long → the current span doesn't count toward activity.
    private let idleThreshold: TimeInterval = 300

    init(environment: AppEnvironment) {
        let engine = GrowthEngine(rules: .themed)
        let townStore = JSONFileStore<TownState>(url: environment.dataDirectory.appendingPathComponent("town.json"))
        let settingsStore = JSONFileStore<AppSettings>(url: environment.dataDirectory.appendingPathComponent("settings.json"))

        let loaded: TownState
        switch townStore.load() {
        case .loaded(let saved):
            loaded = saved
        case .missing:
            loaded = TownState()
        case .recovered(let backup):
            loaded = TownState()
            NSLog("Oddly Town: town.json was unreadable and has been moved to %@. Starting a fresh town.",
                  backup?.path ?? "(could not back up)")
        }
        let settings = settingsStore.load().value ?? AppSettings()
        let journalStore = JSONFileStore<Journal>(url: environment.dataDirectory.appendingPathComponent("journal.json"))
        let journalLoad = journalStore.load()
        if case .recovered(let backup) = journalLoad {
            NSLog("Oddly Town: journal.json was unreadable and has been moved to %@. Starting a fresh journal.",
                  backup?.path ?? "(could not back up)")
        }
        let journal = journalLoad.value ?? Journal()

        self.environment = environment
        overlay = OverlayWindowController(framesPerSecond: environment.ambientFramesPerSecond,
                                          showsRenderStats: environment.showsRenderStats,
                                          renderer: environment.ambientRenderer,
                                          snapsToArtPixels: environment.ambientSnapsToArtPixels)
        self.engine = engine
        self.townStore = townStore
        self.settingsStore = settingsStore
        self.journalStore = journalStore
        self.journal = journal
        self.state = loaded
        events = EventScheduler(start: Date())
        classifier = ActivityClassifier(overrides: settings.categoryOverrides, kindOverrides: settings.kindOverrides)
        model = AppModel(
            settings: settings,
            status: TownStatus(progress: engine.progress(of: loaded), remainingToday: nil,
                               activitySeconds: loaded.activitySeconds, features: [], isDemo: false),
            rules: engine.rules,
            dataDirectory: environment.dataDirectory,
            isDeveloper: environment.isDeveloper
        )
        super.init()
    }

    // MARK: Lifecycle

    func start() {
        model.onSettingsChanged = { [weak self] old, new in self?.settingsDidChange(from: old, to: new) }
        model.onRequestTracking = { [weak self] enabled in self?.setTrackingEnabled(enabled) }
        model.onResetActivity = { [weak self] in self?.confirmResetActivity() }
        model.onResetTown = { [weak self] in self?.confirmResetTown() }
        model.onResetPosition = { [weak self] in self?.resetWindowPosition() }
        model.onPlaceDecor = { [weak self] slot, item in self?.placeDecor(item, inSlot: slot) }
        model.onChooseTheme = { [weak self] theme in self?.chooseTheme(theme) }
        model.onSetFeatureHidden = { [weak self] feature, hidden in self?.setFeature(feature, hidden: hidden) }
        model.onCloseTownMode = { [weak self] in self?.closeTownMode() }
        model.onSetOpenAtLogin = { [weak self] on in self?.setOpenAtLogin(on) }
        model.onOpenLoginItemsSettings = { LoginItem.openSystemSettings() }

        overlay.onClick = { [weak self] in self?.townClicked() }
        overlay.scene.onChat = { [weak self] a, b in self?.writeJournal(.chat(a, b)) }
        overlay.onDoubleClick = { [weak self] in self?.openTownMode() }
        overlay.onMoved = { [weak self] origin in self?.townDragged(to: origin) }
        overlay.apply(model.settings)

        monitor.onChange = { [weak self] bundleID in self?.frontmostAppChanged(bundleID) }
        if model.settings.activityTrackingEnabled { monitor.start() }

        menuBar = MenuBarController(controller: self)

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        workspace.addObserver(self, selector: #selector(applyMotionPreference),
                              name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        // Login Items can be changed in System Settings while we run; re-read when the user comes back.
        NotificationCenter.default.addObserver(self, selector: #selector(refreshLoginItem),
                                               name: NSApplication.didBecomeActiveNotification, object: nil)
        applyMotionPreference()
        refreshLoginItem()

        lastTick = Date()
        let timer = Timer(timeInterval: environment.tickInterval, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        timer.tolerance = environment.tickInterval * 0.2
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer

        refresh()
    }

    /// For `--measure`: which Ambient renderer runs, and its tick/frame counts (timer renderer only).
    var ambientRendererName: String { overlay.rendererName }
    var ambientFrameCounts: AmbientFrameCounts? { overlay.frameCounts }

    func shutdown() {
        tick()
        if let credit = accumulator.suspend(at: Date()) { apply(credit) }
        saveState()
    }

    /// Every scene currently drawing the town (Ambient, plus Town Mode / Capture Studio when open).
    private var scenes: [TownScene] {
        [overlay.scene] + (townMode.map { [$0.scene] } ?? []) + (captureStudio.map { [$0.scene] } ?? [])
    }

    // MARK: Time

    @objc private func tick() {
        let now = Date()
        // Clamp so a stalled timer or missed sleep notification can't grant hours at once.
        let elapsed = min(max(0, now.timeIntervalSince(lastTick)), environment.tickInterval * 3)
        lastTick = now

        let levelBefore = engine.level(of: state)
        state = engine.advancing(state, by: elapsed * environment.timeScale, now: now,
                                 applyDailyCap: !environment.isDeveloper)
        if model.settings.activityTrackingEnabled,
           let credit = accumulator.checkpoint(at: now, isIdle: IdleTime.seconds() >= idleThreshold) {
            apply(credit)
        }

        ticksSinceSave += 1
        if engine.level(of: state) != levelBefore || Double(ticksSinceSave) * environment.tickInterval >= 300 {
            saveState()
        }
        refresh()
        updateEvents(now: now, elapsed: elapsed)
    }

    @objc private func willSleep() {
        tick()
        if let credit = accumulator.suspend(at: Date()) { apply(credit) }
        saveState()
    }

    @objc private func didWake() {
        lastTick = Date()
        accumulator.resume(at: Date())
    }

    // MARK: Accessibility

    /// System Settings → Accessibility → Display → Reduce Motion freezes the decorative loops
    /// (clouds, trees, smoke, bunting, stars, fireflies) in Ambient and Town Mode. Residents
    /// keep living. Capture Studio ignores it: it exists to record motion.
    @objc private func applyMotionPreference() {
        let on = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        model.reducesMotion = on
        overlay.scene.setReduceMotion(on)
        townMode?.scene.setReduceMotion(on)
        overlay.requestRedraw()
        if !model.settings.welcomeSeen && environment.measureSeconds == nil { showWelcome() }
    }

    // MARK: Welcome

    /// First launch (and once for earlier-beta users): both opt-ins shown ticked; the
    /// answer is applied only when the user presses Start.
    func showWelcome() {
        windows.show(id: "welcome", title: "Oddly Town", closable: false) {
            WelcomeView { [weak self] tracking, openAtLogin in
                self?.finishWelcome(tracking: tracking, openAtLogin: openAtLogin)
            }
        }
    }

    private func finishWelcome(tracking: Bool, openAtLogin: Bool) {
        windows.close(id: "welcome")
        var settings = model.settings
        settings.welcomeSeen = true
        // The Welcome itself is the consent, so no second "Turn On?" alert here.
        settings.activityTrackingEnabled = tracking
        model.settings = settings
        refreshLoginItem()
        if openAtLogin && model.loginItem != .on { setOpenAtLogin(true) }
    }

    // MARK: Open at Login

    @objc private func refreshLoginItem() {
        let state = LoginItem.state
        if model.loginItem != state { model.loginItem = state }
    }

    func setOpenAtLogin(_ on: Bool) {
        do {
            try LoginItem.set(on)
        } catch {
            NSLog("Oddly Town: could not change Open at Login: %@", "\(error)")
            let alert = NSAlert(error: error)
            alert.messageText = on ? "Couldn't add Oddly Town to Login Items" : "Couldn't remove Oddly Town from Login Items"
            NSApp.activate()
            alert.runModal()
        }
        refreshLoginItem()
        if on && model.loginItem == .needsApproval { confirmLoginItemApproval() }
    }

    private func confirmLoginItemApproval() {
        let alert = NSAlert()
        alert.messageText = "Allow Oddly Town in Login Items"
        alert.informativeText = "macOS needs your OK before Oddly Town can open at login. Turn it on under System Settings → General → Login Items."
        alert.addButton(withTitle: "Open Login Items")
        alert.addButton(withTitle: "Later")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn { LoginItem.openSystemSettings() }
    }

    // MARK: Events

    private func updateEvents(now: Date, elapsed: TimeInterval) {
        guard let snapshot = lastSnapshot else { return }
        let context = EventContext(level: snapshot.level, phase: snapshot.phase, lateNight: snapshot.lateNight,
                                   residentCount: snapshot.residentCount,
                                   isVisible: overlay.isAnimating || townMode != nil || captureStudio != nil,
                                   weather: snapshot.weather)
        apply(events.update(now: now, elapsed: elapsed, context: context, using: &eventRNG))
    }

    private func apply(_ changes: [EventChange]) {
        for change in changes {
            switch change {
            case .started(let kind, let duration):
                scenes.forEach { $0.startEvent(kind, duration: duration) }
                writeJournal(.event(kind, festive: lastSnapshot?.features.contains(.festivalBunting) == true))
                overlay.requestRedraw(for: 1)
            case .ended(let kind):
                scenes.forEach { $0.endEvent(kind) }
            }
        }
    }

    // MARK: Activity

    private func frontmostAppChanged(_ bundleID: String?) {
        let category = bundleID.map { classifier.category(forBundleID: $0) }
        let kind = bundleID.map { classifier.kind(forBundleID: $0) }
        if let credit = accumulator.switchTo(category, kind: kind, at: Date()) { apply(credit) }
    }

    private func apply(_ credit: ActivityCredit) {
        state = engine.recordingActivity(state, category: credit.category, seconds: credit.seconds * environment.timeScale,
                                         kind: credit.kind)
    }

    func setTrackingEnabled(_ enabled: Bool) {
        guard enabled != model.settings.activityTrackingEnabled else { return }
        if enabled && !confirmTrackingConsent() {
            model.objectWillChange.send() // snap the SwiftUI toggle back
            return
        }
        model.settings.activityTrackingEnabled = enabled
    }

    private func startTracking() {
        accumulator = ActivityAccumulator()
        monitor.start()
    }

    private func stopTracking() {
        if let credit = accumulator.suspend(at: Date()) { apply(credit) }
        accumulator = ActivityAccumulator()
        monitor.stop()
        saveState()
    }

    private func confirmTrackingConsent() -> Bool {
        let alert = NSAlert()
        alert.messageText = "Let your apps shape the town?"
        alert.informativeText = """
        Oddly Town will note which app is in front and sort it into one of five categories \
        (Development, Creative, Productivity, Entertainment, Other). Only the estimated total \
        time per category is saved, locally on this Mac.

        It does not read window contents, websites, documents, keystrokes or the screen, \
        needs no special permissions, and sends nothing anywhere. You can turn this off or \
        erase the history at any time.
        """
        alert.addButton(withTitle: "Turn On")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn
    }

    // MARK: Settings

    private func settingsDidChange(from old: AppSettings, to new: AppSettings) {
        do { try settingsStore.save(new) } catch { NSLog("Oddly Town: could not save settings: %@", "\(error)") }
        overlay.apply(new)
        if old.categoryOverrides != new.categoryOverrides || old.kindOverrides != new.kindOverrides {
            classifier = ActivityClassifier(overrides: new.categoryOverrides, kindOverrides: new.kindOverrides)
        }
        if old.activityTrackingEnabled != new.activityTrackingEnabled {
            new.activityTrackingEnabled ? startTracking() : stopTracking()
        }
        refresh()
    }

    func toggleVisible() { model.settings.townVisible.toggle() }
    func toggleAnimations() { model.settings.animationsEnabled.toggle() }
    func toggleClickThrough() { model.settings.clickThrough.toggle() }

    func resetWindowPosition() {
        var settings = model.settings
        settings.customOrigin = nil
        settings.corner = .bottomRight
        settings.townVisible = true
        model.settings = settings // one assignment → one apply/save
        overlay.placeOnPrimaryScreen()
    }

    private func townDragged(to origin: CGPoint) {
        // Assign once: setting the fields separately would briefly snap the window to a corner.
        var settings = model.settings
        settings.customOrigin = SavedPoint(x: Double(origin.x), y: Double(origin.y))
        settings.corner = .custom
        model.settings = settings
    }

    // MARK: Town Mode

    var isTownModeOpen: Bool { townMode != nil }

    func openTownMode() {
        if let townMode {
            townMode.show()
            return
        }
        captureStudio?.close() // one big view of the town at a time
        let controller = TownModeWindowController(model: model)
        controller.onClose = { [weak self] in self?.townModeDidClose() }
        controller.scene.onSelect = { [weak self] selection in self?.townSelectionChanged(selection) }
        controller.scene.onChat = { [weak self] a, b in self?.writeJournal(.chat(a, b)) }
        townMode = controller
        if let lastSnapshot { controller.scene.apply(lastSnapshot) }
        controller.scene.setTag(sceneTag)
        controller.scene.setReduceMotion(model.reducesMotion)
        overlay.setSuspended(true)
        model.isTownModeOpen = true
        controller.show()

        // Only while Town Mode is open: keep the "selected resident" text current.
        let timer = Timer(timeInterval: 2, target: self, selector: #selector(refreshSelection), userInfo: nil, repeats: true)
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        selectionTimer = timer
    }

    func closeTownMode() {
        townMode?.close() // → townModeDidClose
    }

    private func townModeDidClose() {
        selectionTimer?.invalidate()
        selectionTimer = nil
        townMode = nil
        selection = nil
        model.selection = nil
        model.isTownModeOpen = false
        overlay.setSuspended(captureStudio != nil)
        overlay.requestRedraw()
    }

    private func townSelectionChanged(_ selection: TownSelection?) {
        self.selection = selection
        refreshSelection()
    }

    @objc private func refreshSelection() {
        model.selection = selection.map(describe)
    }

    private func describe(_ selection: TownSelection) -> SelectionInfo {
        let level = lastSnapshot?.level ?? 1
        switch selection {
        case .resident(let index):
            let look = TownArt.residentLooks[index]
            let doing = townMode?.scene.residentActivity(index)?.displayName(outing: lastSnapshot?.outing) ?? "At home"
            let home = TownLife.home(forResident: index) == .cottage ? "Lives in the red cottage." : "Lives in the blue house."
            return SelectionInfo(title: look.name, detail: "\(doing). \(home)")
        case .feature(let feature):
            return SelectionInfo(title: feature.displayName, detail: feature.story)
        case .cottage:
            return SelectionInfo(title: "Red cottage", detail: "The first house in town. Mori lives here, and Pip from Level 2.")
        case .slot(let slot):
            let decor = demo?.decor ?? state.decor
            guard let item = decor.item(inSlot: slot) else {
                return SelectionInfo(title: "Spot \(slot + 1)", detail: "An empty spot. Choose a decoration below.", slot: slot)
            }
            let note = item.minimumLevel > level ? " Appears when the town reaches Level \(item.minimumLevel)." : ""
            let seat = item.isSeat ? " Residents sit here." : ""
            return SelectionInfo(title: item.displayName, detail: "Spot \(slot + 1).\(seat)\(note)", slot: slot)
        }
    }

    /// Settings → Next buildings. Only blocks still to come change; Demo towns are left alone.
    private func chooseTheme(_ theme: TownTheme?) {
        guard state.chosenTheme != theme else { return }
        state.chosenTheme = theme
        saveState()
        refresh()
    }

    private func placeDecor(_ item: DecorItem?, inSlot slot: Int) {
        if demo != nil {
            demo?.decor.place(item, inSlot: slot)
        } else {
            state.decor.place(item, inSlot: slot)
            saveState()
        }
        refresh()
        refreshSelection()
    }

    private func setFeature(_ feature: TownFeature, hidden: Bool) {
        if demo != nil {
            demo?.decor.setHidden(hidden, feature)
        } else {
            state.decor.setHidden(hidden, feature)
            saveState()
        }
        refresh()
    }

    // MARK: Status & windows

    var statusLine: String {
        let progress = model.status.progress
        let prefix = demo != nil ? "Demo · " : ""
        if progress.secondsToNext == nil { return "\(prefix)Level \(progress.level) · fully grown" }
        return "\(prefix)Level \(progress.level) · \(Int(progress.fractionToNext * 100))% to Level \(progress.level + 1)"
    }

    private func townClicked() {
        let now = Date()
        if let last = lastStatusClick, now.timeIntervalSince(last) < 4, let line = bubbleJournalLine(now: now) {
            overlay.scene.showStatus(line)
            lastStatusClick = nil
        } else {
            overlay.scene.showStatus(statusLine)
            lastStatusClick = now
        }
        overlay.requestRedraw(for: 4.5)
    }

    private func bubbleJournalLine(now: Date) -> String? {
        guard demo == nil, let latest = journal.latest else { return nil }
        return Calendar.current.isDate(latest.time, inSameDayAs: now) ? "Today: \(latest.text)" : "Lately: \(latest.text)"
    }

    // MARK: Journal

    private var residentNames: [String] { TownArt.residentLooks.map(\.name) }

    /// Writes a line (never in Demo Mode) and saves the journal if anything was added.
    private func writeJournal(_ moment: JournalMoment) {
        guard demo == nil else { return }
        guard journal.record(moment, at: Date(), names: residentNames) != nil else { return }
        saveJournal()
        publishJournal()
    }

    /// Season changes, level-ups, arrivals and showers, seen on each real refresh.
    private func observeForJournal(_ snapshot: TownSnapshot) {
        let seasonBefore = journal.lastSeason
        let newSeason = journal.noteSeason(snapshot.season)
        if let newSeason { writeJournal(newSeason) } else if seasonBefore != journal.lastSeason { saveJournal() }
        let moments = journalWatcher.changes(level: engine.level(of: state), unlocked: engine.unlockedFeatures(of: state),
                                             weather: snapshot.weather, snowedThisSeason: journal.snowedThisSeason,
                                             blocks: state.blocks)
        for moment in moments { writeJournal(moment) }
    }

    private func saveJournal() {
        do { try journalStore.save(journal) } catch { NSLog("Oddly Town: could not save journal: %@", "\(error)") }
    }

    private func publishJournal() {
        let recent = demo == nil ? journal.recent(7) : []
        if model.journal != recent { model.journal = recent }
    }

    func showStatusWindow() {
        windows.show(id: "status", title: "Town Status") { StatusView(model: model) }
    }

    func showSettingsWindow() {
        refreshLoginItem()
        windows.show(id: "settings", title: "Oddly Town Settings") { SettingsView(model: model) }
    }

    private func confirm(_ title: String, _ detail: String, action: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.alertStyle = .warning
        alert.addButton(withTitle: action)
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func confirmResetActivity() {
        guard confirm("Erase activity history?",
                      "All saved category times are deleted. Buildings that came from activity will disappear and the buildings behind town turn to farmland (except ones you picked under Next buildings), along with their journal lines; time-based growth is kept.",
                      action: "Erase") else { return }
        state = state.forgettingActivity()
        // Buildings that came from activity leave the journal too, so it can't hint at app use.
        let activityKeys = Set(engine.rules.activityUnlocks.map { JournalMoment.arrived($0.feature).key })
        journal.removeEntries { activityKeys.contains($0.key) || $0.key.hasPrefix("block:") || $0.key.hasPrefix("outing:") }
        saveJournal()
        publishJournal()
        accumulator = ActivityAccumulator()
        if model.settings.activityTrackingEnabled { monitor.reportCurrent() }
        saveState()
        refresh()
    }

    private func confirmResetTown() {
        guard confirm("Start a new town?",
                      "Level, growth, activity history and the town journal are reset to the beginning. Your decoration choices are kept.",
                      action: "Reset Town") else { return }
        state = TownState(decor: state.decor)
        journal = Journal()
        journalWatcher = JournalWatcher()
        saveJournal()
        accumulator = ActivityAccumulator()
        saveState()
        refresh()
    }

    // MARK: Snapshot

    private func currentSnapshot(now: Date) -> TownSnapshot {
        if let demo {
            let season = demo.season ?? model.settings.seasons.season(at: now)
            return TownSnapshot.make(
                level: demo.level,
                features: demoUnlocked(demo),
                decor: demo.decor,
                phase: demo.phase ?? DayPhase.at(now),
                lateNight: demo.phase == nil && TownSnapshot.isLateNight(now),
                season: season,
                weather: demo.weather ?? WeatherForecast.weather(at: now, season: season, seed: state.weatherSeed),
                blocks: demoBlocks(demo)
            )
        }
        return TownSnapshot.make(state: state, engine: engine, now: now, seasons: model.settings.seasons)
    }

    /// The demo level's blocks: all in the chosen theme, or this town's own (Countryside past them).
    private func demoBlocks(_ demo: DemoState) -> [TownTheme] {
        let count = engine.blockCount(forLevel: demo.level)
        if let theme = demo.theme { return Array(repeating: theme, count: count) }
        return (0..<count).map { state.blocks.indices.contains($0) ? state.blocks[$0] : .countryside }
    }

    private func demoUnlocked(_ demo: DemoState) -> Set<TownFeature> {
        engine.levelFeatures(forLevel: demo.level).union(demo.extras)
    }

    /// Corner label so screen recordings of demos or sped-up time can't pass for real progress.
    private var sceneTag: String? {
        if demo != nil { return "DEMO" }
        if environment.isDeveloper { return "DEV ×\(Int(environment.timeScale))" }
        return nil
    }

    private func refresh() {
        let now = Date()
        let snapshot = currentSnapshot(now: now)
        if demo == nil { observeForJournal(snapshot) }
        publishJournal()
        if snapshot != lastSnapshot {
            scenes.forEach { $0.apply(snapshot) }
            overlay.requestRedraw(for: 4)
            lastSnapshot = snapshot
        }
        scenes.forEach { $0.setTag(sceneTag) }
        refreshCaptureTag()
        let progress: GrowthProgress
        let unlocked: Set<TownFeature>
        if let demo {
            progress = engine.progress(of: TownState(growthSeconds: demo.level == 1 ? 0 : engine.rules.levelThresholds[demo.level - 2]))
            unlocked = demoUnlocked(demo)
        } else {
            progress = engine.progress(of: state)
            unlocked = engine.unlockedFeatures(of: state)
        }
        model.status = TownStatus(
            progress: progress,
            remainingToday: engine.remainingToday(state, now: now),
            activitySeconds: state.activitySeconds,
            features: snapshot.features,
            unlocked: unlocked,
            isDemo: demo != nil,
            season: snapshot.season,
            weather: snapshot.weather,
            nextBlock: demo == nil ? engine.blockForecast(state) : nil
        )
        let decor = demo?.decor ?? state.decor
        if model.decor != decor { model.decor = decor }
        if model.chosenTheme != state.chosenTheme { model.chosenTheme = state.chosenTheme }
    }

    private func saveState() {
        ticksSinceSave = 0
        do { try townStore.save(state) } catch { NSLog("Oddly Town: could not save town: %@", "\(error)") }
    }

    // MARK: Capture Studio

    var isCaptureStudioOpen: Bool { captureStudio != nil }

    /// Developer only: opens the recording view. Turns Demo Mode on (nothing is saved)
    /// and starts from the first preset.
    func openCaptureStudio() {
        if let captureStudio {
            captureStudio.show()
            return
        }
        closeTownMode()
        if demo == nil { setDemoMode(true) }
        let studio = CaptureWindowController(controller: self)
        studio.onClose = { [weak self] in self?.captureStudioDidClose() }
        captureStudio = studio
        if let lastSnapshot { studio.scene.apply(lastSnapshot) }
        overlay.setSuspended(true)
        studio.show()
        applyCapturePreset(CapturePreset.all[0])
    }

    private func captureStudioDidClose() {
        captureStudio = nil
        overlay.setSuspended(townMode != nil)
        overlay.requestRedraw()
    }

    /// Sets level, time, buildings and decorations in one go, then what residents do.
    func applyCapturePreset(_ preset: CapturePreset) {
        stopDemoCycle()
        demo = DemoState(level: preset.level, phase: preset.phase, extras: preset.extras, decor: preset.decor,
                         season: preset.season)
        refresh()
        if let activity = preset.residents { demoResidents(activity) }
        captureStudio?.didApply(preset)
    }

    func setDemoExtras(_ extras: Set<TownFeature>) {
        guard demo != nil else { return }
        demo?.extras = extras
        refresh()
    }

    func setDemoDecor(_ layout: DecorLayout) {
        guard demo != nil else { return }
        demo?.decor = layout
        refresh()
    }

    /// The DEMO tag stays on in Capture Studio unless switched off there (T).
    func refreshCaptureTag() {
        guard let captureStudio else { return }
        captureStudio.scene.setTag(captureStudio.showsTag ? sceneTag : nil)
    }

    // MARK: Developer & Demo Mode

    func setDemoMode(_ on: Bool) {
        demo = on ? DemoState(level: engine.level(of: state), decor: state.decor) : nil
        if !on { stopDemoCycle() }
        refresh()
    }

    func setDemoLevel(_ level: Int) {
        guard demo != nil else { return }
        demo?.level = min(max(level, 1), engine.rules.maxLevel)
        refresh()
    }

    func setDemoPhase(_ phase: DayPhase?) {
        guard demo != nil else { return }
        stopDemoCycle()
        demo?.phase = phase
        refresh()
    }

    func setDemoTheme(_ theme: TownTheme?) {
        guard demo != nil else { return }
        demo?.theme = theme
        refresh()
    }

    func setDemoSeason(_ season: Season?) {
        guard demo != nil else { return }
        demo?.season = season
        refresh()
    }

    /// The season the scenes are showing right now (real or Demo).
    var currentSeason: Season { lastSnapshot?.season ?? .summer }

    func setDemoWeather(_ weather: Weather?) {
        guard demo != nil else { return }
        demo?.weather = weather
        refresh()
    }

    var currentWeather: Weather { lastSnapshot?.weather ?? .clear }

    func toggleDemoCycle() {
        guard demo != nil else { return }
        if demo?.cycling == true {
            stopDemoCycle()
            return
        }
        demo?.cycling = true
        if demo?.phase == nil { demo?.phase = .day }
        let timer = Timer(timeInterval: 5, target: self, selector: #selector(advanceDemoPhase), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        demoCycleTimer = timer
        refresh()
    }

    private func stopDemoCycle() {
        demoCycleTimer?.invalidate()
        demoCycleTimer = nil
        demo?.cycling = false
    }

    @objc private func advanceDemoPhase() {
        guard let current = demo?.phase else { return }
        let all = DayPhase.allCases
        let next = all[((all.firstIndex(of: current) ?? 0) + 1) % all.count]
        demo?.phase = next
        refresh()
    }

    func toggleDemoFeature(_ feature: TownFeature) {
        guard var current = demo else { return }
        if current.extras.contains(feature) {
            current.extras.remove(feature)
        } else {
            current.extras.insert(feature)
        }
        demo = current
        refresh()
    }

    /// Demo: start an event now (still one at a time — it replaces any running event).
    func demoTriggerEvent(_ kind: TownEventKind) {
        guard demo != nil else { return }
        apply(events.force(kind, now: Date()))
    }

    /// Demo: every resident switches to `activity`; normal life resumes afterwards.
    func demoResidents(_ activity: ResidentActivity) {
        guard demo != nil else { return }
        scenes.forEach { $0.demoForce(activity) }
        overlay.requestRedraw(for: 2)
    }

    /// Developer mode only: adds real (dev-folder) progress to test growth and unlocks end to end.
    func devAddGrowth(hours: Double) {
        guard environment.isDeveloper else { return }
        state = engine.advancing(state, by: hours * GrowthRules.hour, now: Date(), applyDailyCap: false)
        saveState()
        refresh()
    }

    func devAddActivity(_ category: ActivityCategory, minutes: Double) {
        guard environment.isDeveloper else { return }
        state = engine.recordingActivity(state, category: category, seconds: minutes * 60)
        saveState()
        refresh()
    }
}
