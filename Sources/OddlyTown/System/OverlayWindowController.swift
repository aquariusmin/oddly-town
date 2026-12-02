import AppKit
import SpriteKit
import OddlyTownCore

/// Borderless, transparent, non-activating panel: it never takes keyboard focus
/// from the app you're working in.
final class OverlayPanel: NSPanel {
    /// Just above desktop icons: the town sits on the desktop, behind normal windows.
    static let desktopLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)

    static func make(size: CGSize) -> OverlayPanel {
        let panel = OverlayPanel(contentRect: NSRect(origin: .zero, size: size),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.configure()
        return panel
    }

    private func configure() {
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isFloatingPanel = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        isMovable = false // dragging is handled by TownView so clicks and drags can be told apart
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Owns the Ambient Mode panel and decides when SpriteKit should render at all.
/// The town is drawn by SpriteKit's `TownView`, or with `ODDLY_AMBIENT_RENDERER=timer|bitmap` by
/// `AmbientRenderView` (own timer, skips unchanged frames; falls back to `TownView` without Metal).
/// Rendering stops when the town is hidden, paused, occluded, the displays sleep,
/// or Town Mode is open (the overlay steps aside while the big window shows the town).
@MainActor
final class OverlayWindowController: NSObject {
    nonisolated static let defaultFramesPerSecond = 12
    /// `ODDLY_AMBIENT_FPS` can change it for performance checks; 0 never renders.
    let framesPerSecond: Int

    let panel: OverlayPanel
    let townView: any AmbientTownView
    /// "skview", "timer" or "bitmap", for `--measure` labels.
    let rendererName: String
    let scene: TownScene

    var onClick: (() -> Void)?
    var onDoubleClick: (() -> Void)?
    var onMoved: ((CGPoint) -> Void)?

    private var settings = AppSettings()
    private var suspended = false
    private var hasPlaced = false
    private var occluded = false
    private var displaysAsleep = false
    private var redrawTimer: Timer?

    init(framesPerSecond: Int = OverlayWindowController.defaultFramesPerSecond, showsRenderStats: Bool = false,
         renderer: AmbientRenderer = .skview, snapsToArtPixels: Bool = false) {
        self.framesPerSecond = framesPerSecond
        let defaults = AppSettings()
        let size = CGSize(width: defaults.windowWidth, height: defaults.windowHeight)
        panel = OverlayPanel.make(size: size)
        let scene = TownScene(pixelScale: defaults.pixelScale, interactive: false)
        self.scene = scene
        let frame = NSRect(origin: .zero, size: size)
        let output: AmbientRenderView.Output? = switch renderer {
        case .skview: nil
        case .timer: .metal(snapsToArtPixels: snapsToArtPixels)
        case .bitmap: .bitmap
        }
        if let output, let view = AmbientRenderView(frame: frame, scene: scene, artRoot: scene.world, artSize: TownScene.artSize,
                                                    framesPerSecond: framesPerSecond, output: output) {
            townView = view
            switch output {
            case .metal(let snaps): rendererName = snaps ? "timer, art-pixel snap" : "timer"
            case .bitmap: rendererName = BitmapFrameOutput.Upload.current == .image ? "bitmap, image upload" : "bitmap"
            }
        } else {
            let view = TownView(frame: frame)
            view.allowsTransparency = true
            view.preferredFramesPerSecond = max(1, framesPerSecond)
            if showsRenderStats {
                view.showsFPS = true
                view.showsNodeCount = true
                view.showsDrawCount = true
                view.showsQuadCount = true
            }
            view.presentScene(scene)
            townView = view
            rendererName = "skview"
        }
        super.init()

        townView.autoresizingMask = [.width, .height]
        panel.contentView = townView

        townView.tracker.onClick = { [weak self] in self?.onClick?() }
        townView.tracker.onDoubleClick = { [weak self] in self?.onDoubleClick?() }
        townView.tracker.onDragEnded = { [weak self] in
            guard let self else { return }
            self.onMoved?(self.panel.frame.origin)
        }

        NotificationCenter.default.addObserver(self, selector: #selector(occlusionChanged),
                                               name: NSWindow.didChangeOcclusionStateNotification, object: panel)
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(displaysDidSleep), name: NSWorkspace.screensDidSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(displaysDidWake), name: NSWorkspace.screensDidWakeNotification, object: nil)
    }

    var isAnimating: Bool {
        isShown && settings.animationsEnabled && !occluded && !displaysAsleep && framesPerSecond > 0
    }

    /// Visible on screen right now (not hidden by the user, not stepped aside for Town Mode).
    var isShown: Bool { settings.townVisible && !suspended }

    /// Town Mode open: hide the overlay and stop rendering it entirely.
    func setSuspended(_ on: Bool) {
        guard on != suspended else { return }
        suspended = on
        updateVisibility()
        updateRendering()
    }

    func apply(_ new: AppSettings) {
        let old = settings
        settings = new

        panel.ignoresMouseEvents = new.clickThrough
        townView.tracker.dragEnabled = !new.clickThrough
        panel.level = new.floatAboveWindows ? .floating : OverlayPanel.desktopLevel
        var behavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        if new.showOverFullScreenApps { behavior.insert(.fullScreenAuxiliary) }
        panel.collectionBehavior = behavior

        scene.setPixelScale(new.pixelScale)
        if !hasPlaced || old.windowWidth != new.windowWidth || old.corner != new.corner || old.customOrigin != new.customOrigin {
            placeWindow(preferPrimary: !hasPlaced)
        }
        updateVisibility()
        updateRendering()
    }

    private func updateVisibility() {
        if isShown {
            panel.orderFrontRegardless()
        } else {
            panel.orderOut(nil)
        }
    }

    /// Timer and bitmap renderers only: counts and main-thread seconds per step since launch.
    var frameCounts: AmbientFrameCounts? {
        (townView as? AmbientRenderView).map {
            AmbientFrameCounts(ticks: $0.ticks, draws: $0.draws, updateSeconds: $0.updateSeconds,
                               signatureSeconds: $0.signatureSeconds, drawSeconds: $0.drawSeconds,
                               drawSteps: $0.drawSteps, signatureSteps: $0.signatureSteps,
                               colorConversions: $0.colorConversions)
        }
    }

    func placeOnPrimaryScreen() {
        placeWindow(preferPrimary: true)
    }

    /// Lets one frame (or a short animation like the status bubble) draw while paused.
    func requestRedraw(for seconds: TimeInterval = 0.5) {
        guard isShown, townView.isPaused || redrawTimer != nil else { return }
        townView.isPaused = false
        redrawTimer?.invalidate()
        let timer = Timer(timeInterval: seconds, target: self, selector: #selector(redrawExpired), userInfo: nil, repeats: false)
        RunLoop.main.add(timer, forMode: .common)
        redrawTimer = timer
    }

    // MARK: Private

    private func placeWindow(preferPrimary: Bool) {
        let size = CGSize(width: settings.windowWidth, height: settings.windowHeight)
        let visibleFrames = NSScreen.screens.map(\.visibleFrame) // screens[0] is the menu-bar screen
        guard !visibleFrames.isEmpty else { return }

        let frame: CGRect
        if settings.corner == .custom, let origin = settings.customOrigin {
            let rect = CGRect(origin: CGPoint(x: origin.x, y: origin.y), size: size)
            let index = OverlayLayout.bestScreenIndex(for: rect, visibleFrames: visibleFrames) ?? 0
            frame = OverlayLayout.clamp(rect, into: visibleFrames[index])
        } else {
            let index = preferPrimary ? 0 : (OverlayLayout.bestScreenIndex(for: panel.frame, visibleFrames: visibleFrames) ?? 0)
            frame = OverlayLayout.frame(corner: settings.corner, size: size, in: visibleFrames[index])
        }
        panel.setFrame(frame, display: true)
        hasPlaced = true
    }

    private func updateRendering() {
        let animate = isAnimating
        scene.setAnimating(animate)
        if animate {
            redrawTimer?.invalidate()
            redrawTimer = nil
            townView.isPaused = false
        } else if redrawTimer == nil {
            townView.isPaused = true
        }
    }

    @objc private func redrawExpired() {
        redrawTimer = nil
        updateRendering()
    }

    @objc private func occlusionChanged() {
        occluded = !panel.occlusionState.contains(.visible)
        updateRendering()
    }

    @objc private func screensChanged() {
        placeWindow(preferPrimary: false)
    }

    @objc private func displaysDidSleep() {
        displaysAsleep = true
        updateRendering()
    }

    @objc private func displaysDidWake() {
        displaysAsleep = false
        updateRendering()
    }
}
