import AppKit
import Metal
import QuartzCore
import SpriteKit

/// Click / double-click / drag-to-move handling shared by both Ambient views.
@MainActor
final class ClickDragTracker {
    var onClick: (() -> Void)?
    var onDoubleClick: (() -> Void)?
    var onDragEnded: (() -> Void)?
    var dragEnabled = true

    private var mouseDownLocation: NSPoint?
    private var windowOriginAtMouseDown: NSPoint?
    private var dragged = false

    func mouseDown(in window: NSWindow?) {
        mouseDownLocation = NSEvent.mouseLocation
        windowOriginAtMouseDown = window?.frame.origin
        dragged = false
    }

    func mouseDragged(in window: NSWindow?) {
        guard dragEnabled, let start = mouseDownLocation, let origin = windowOriginAtMouseDown, let window else { return }
        let now = NSEvent.mouseLocation
        let dx = now.x - start.x, dy = now.y - start.y
        if !dragged && hypot(dx, dy) < 3 { return }
        dragged = true
        window.setFrameOrigin(NSPoint(x: origin.x + dx, y: origin.y + dy))
    }

    func mouseUp(_ event: NSEvent) {
        if dragged {
            onDragEnded?()
        } else if mouseDownLocation != nil {
            // The first click of a double-click still shows the status bubble; that's harmless.
            if event.clickCount >= 2 { onDoubleClick?() } else { onClick?() }
        }
        mouseDownLocation = nil
        dragged = false
    }
}

/// Timer-renderer counters for `--measure`.
struct AmbientFrameCounts {
    var ticks: Int
    var draws: Int
    var updateSeconds: Double
    var signatureSeconds: Double
    var drawSeconds: Double
    /// Main-thread seconds inside `draw()` by step, when the output times them (bitmap).
    var drawSteps: [(name: String, seconds: Double)] = []
    /// The same for `signature()`.
    var signatureSteps: [(name: String, seconds: Double)] = []
    /// Colour-space conversions (bitmap), nil if not counted.
    var colorConversions: Int?
}

/// What `OverlayWindowController` needs from the view that shows the Ambient town.
@MainActor
protocol AmbientTownView: NSView {
    var tracker: ClickDragTracker { get }
    var isPaused: Bool { get set }
}

/// The default Ambient view: SpriteKit's own render loop.
/// Its display link wakes on every screen refresh even at a low frame rate.
final class TownView: SKView, AmbientTownView {
    let tracker = ClickDragTracker()

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { tracker.mouseDown(in: window) }
    override func mouseDragged(with event: NSEvent) { tracker.mouseDragged(in: window) }
    override func mouseUp(with event: NSEvent) { tracker.mouseUp(event) }
}

/// What `AmbientRenderView` draws a frame with.
@MainActor
protocol AmbientFrameOutput: AnyObject {
    /// The view's backing layer.
    var layer: CALayer { get }
    /// The view's size in points or its backing scale changed.
    func resize(to size: CGSize, scale: CGFloat)
    /// Called once per tick after the scene's actions ran: a hash of what a frame would show.
    func signature() -> Int
    /// Draws what the last `signature()` saw. False if it couldn't (try again next tick).
    func draw() -> Bool
    /// Called at the end of every tick, drawn or not.
    func endTick()
    /// Seconds spent in each step of `draw()` since launch, for `--measure`; empty if not timed.
    var drawSteps: [(name: String, seconds: Double)] { get }
    /// The same for `signature()`.
    var signatureSteps: [(name: String, seconds: Double)] { get }
    /// Colour-space conversions since launch, nil if not counted.
    var colorConversions: Int? { get }
}

extension AmbientFrameOutput {
    var drawSteps: [(name: String, seconds: Double)] { [] }
    var signatureSteps: [(name: String, seconds: Double)] { [] }
    var colorConversions: Int? { nil }
}

/// Ambient view that runs the scene from a plain timer, so nothing wakes between frames
/// (no display link), and that skips drawing when a frame would look the same as the last one.
///
/// Each tick runs the scene's actions with `SKRenderer.update(atTime:)` (cheap), asks the
/// output for a hash of what's visible, and only when that changes draws a frame (the
/// expensive part). Outputs:
/// - `MetalFrameOutput` (`ODDLY_AMBIENT_RENDERER=timer`): SpriteKit draws with Metal.
/// - `BitmapFrameOutput` (`ODDLY_AMBIENT_RENDERER=bitmap`): the art is composited on the CPU
///   at art resolution and shown as a layer's contents; Metal never draws.
final class AmbientRenderView: NSView, AmbientTownView {
    enum Output {
        case metal(snapsToArtPixels: Bool)
        case bitmap
    }

    let tracker = ClickDragTracker()
    let framesPerSecond: Int

    /// Ticks and frames actually drawn since launch (for `--measure`).
    private(set) var ticks = 0
    private(set) var draws = 0
    /// Main-thread seconds spent in each step since launch (for `--measure`).
    private(set) var updateSeconds = 0.0
    private(set) var signatureSeconds = 0.0
    private(set) var drawSeconds = 0.0
    /// `drawSeconds` split by step, when the output times them.
    var drawSteps: [(name: String, seconds: Double)] { output.drawSteps }
    var signatureSteps: [(name: String, seconds: Double)] { output.signatureSteps }
    var colorConversions: Int? { output.colorConversions }

    var isPaused = true {
        didSet {
            guard isPaused != oldValue else { return }
            if isPaused { stopTimer() } else { needsFrame = true; startTimer() }
        }
    }

    private let renderer: SKRenderer
    private let output: any AmbientFrameOutput
    private var timer: Timer?
    private var needsFrame = true
    private var lastSignature: Int?

    /// nil when Metal isn't available; the caller falls back to `TownView`.
    /// `artRoot` is the node that holds the art (the town's `world`).
    init?(frame: NSRect, scene: SKScene, artRoot: SKNode, artSize: CGSize, framesPerSecond: Int, output: Output) {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        self.framesPerSecond = max(1, framesPerSecond)
        renderer = SKRenderer(device: device)
        renderer.scene = scene
        renderer.ignoresSiblingOrder = false
        switch output {
        case .metal(let snaps):
            self.output = MetalFrameOutput(device: device, queue: queue, renderer: renderer, scene: scene,
                                           artRoot: artRoot, snapsToArtPixels: snaps)
        case .bitmap:
            self.output = BitmapFrameOutput(scene: scene, artRoot: artRoot, artSize: artSize)
        }
        super.init(frame: frame)
        layer = self.output.layer // layer-hosting: set the layer before wantsLayer
        wantsLayer = true
        resizeOutput()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // MARK: Mouse

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { tracker.mouseDown(in: window) }
    override func mouseDragged(with event: NSEvent) { tracker.mouseDragged(in: window) }
    override func mouseUp(with event: NSEvent) { tracker.mouseUp(event) }

    // MARK: Size

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        resizeOutput()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        resizeOutput()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        resizeOutput()
    }

    private func resizeOutput() {
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        output.resize(to: bounds.size, scale: scale)
        needsFrame = true
    }

    // MARK: Frames

    private func startTimer() {
        guard timer == nil else { return }
        let interval = 1 / Double(framesPerSecond)
        let repeating = Timer(timeInterval: interval, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        repeating.tolerance = interval * 0.1
        RunLoop.main.add(repeating, forMode: .common)
        timer = repeating
        tick()
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    @objc private func tick() {
        ticks += 1
        let start = CACurrentMediaTime()
        renderer.update(atTime: start)
        let updated = CACurrentMediaTime()
        updateSeconds += updated - start
        defer { output.endTick() }

        let signature = output.signature()
        let hashed = CACurrentMediaTime()
        signatureSeconds += hashed - updated
        guard needsFrame || signature != lastSignature else { return }
        if output.draw() {
            lastSignature = signature
            needsFrame = false
            draws += 1
        }
        drawSeconds += CACurrentMediaTime() - hashed
    }
}

/// SpriteKit draws each frame with Metal into a `CAMetalLayer`.
///
/// The hash covers every shown node's on-screen position in device pixels, texture, colour,
/// alpha, scale and text.
///
/// `snapsToArtPixels` (`ODDLY_AMBIENT_SNAP=1`, off by default) rounds every position inside
/// `artRoot` to whole art pixels for the frame, then puts the real positions back so actions
/// carry on unchanged. Slow movement then only redraws when it crosses a pixel.
@MainActor
final class MetalFrameOutput: AmbientFrameOutput {
    let layer: CALayer
    private let metalLayer = CAMetalLayer()
    private let commandQueue: MTLCommandQueue
    private let renderer: SKRenderer
    private let scene: SKScene
    private let artRoot: SKNode
    private let snapsToArtPixels: Bool
    private var backingScale: CGFloat = 2
    private var savedPositions: [(SKNode, CGPoint)] = []

    init(device: MTLDevice, queue: MTLCommandQueue, renderer: SKRenderer, scene: SKScene, artRoot: SKNode,
         snapsToArtPixels: Bool) {
        commandQueue = queue
        self.renderer = renderer
        self.scene = scene
        self.artRoot = artRoot
        self.snapsToArtPixels = snapsToArtPixels
        metalLayer.device = device
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.framebufferOnly = true
        metalLayer.isOpaque = false
        metalLayer.backgroundColor = NSColor.clear.cgColor
        layer = metalLayer
    }

    func resize(to size: CGSize, scale: CGFloat) {
        backingScale = scale
        metalLayer.contentsScale = scale
        metalLayer.drawableSize = CGSize(width: max(1, size.width * scale), height: max(1, size.height * scale))
    }

    func signature() -> Int {
        if snapsToArtPixels { snapPositions() }
        return visibleSignature()
    }

    func endTick() {
        if snapsToArtPixels { restorePositions() }
    }

    /// Encodes and presents one frame. False if no drawable was available.
    func draw() -> Bool {
        guard let drawable = metalLayer.nextDrawable(), let buffer = commandQueue.makeCommandBuffer() else { return false }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        let size = metalLayer.drawableSize
        renderer.render(withViewport: CGRect(origin: .zero, size: size), commandBuffer: buffer, renderPassDescriptor: pass)
        buffer.present(drawable)
        buffer.commit()
        return true
    }

    // MARK: Change detection

    /// A hash of everything that affects the picture. Positions are compared in whole device pixels.
    private func visibleSignature() -> Int {
        var hasher = Hasher()
        let size = metalLayer.drawableSize
        hasher.combine(size.width)
        hasher.combine(size.height)
        let toPixels = backingScale
        // One walk down the tree, carrying the parent's scene-space origin and scale
        // (`convert(_:to:)` per node walks back up the tree every time). Rotation isn't
        // carried into children; nothing in the town rotates a parent.
        func visit(_ node: SKNode, x parentX: CGFloat, y parentY: CGFloat, sx: CGFloat, sy: CGFloat) {
            guard !node.isHidden, node.alpha > 0 else { return }
            let x = parentX + node.position.x * sx
            let y = parentY + node.position.y * sy
            hasher.combine(ObjectIdentifier(node))
            hasher.combine(Int((x * toPixels).rounded()))
            hasher.combine(Int((y * toPixels).rounded()))
            hasher.combine(node.alpha)
            hasher.combine(node.xScale)
            hasher.combine(node.yScale)
            hasher.combine(node.zRotation)
            hasher.combine(node.zPosition)
            if let sprite = node as? SKSpriteNode {
                hasher.combine(sprite.texture.map(ObjectIdentifier.init))
                hasher.combine(sprite.size.width)
                hasher.combine(sprite.size.height)
                hasher.combine(sprite.color)
                hasher.combine(sprite.colorBlendFactor)
            } else if let label = node as? SKLabelNode {
                hasher.combine(label.text)
                hasher.combine(label.fontColor)
                hasher.combine(label.fontSize)
                hasher.combine(label.fontName)
            } else if let shape = node as? SKShapeNode {
                hasher.combine(shape.path.map(ObjectIdentifier.init))
                hasher.combine(shape.fillColor)
                hasher.combine(shape.strokeColor)
                hasher.combine(shape.lineWidth)
            }
            let childSX = sx * node.xScale, childSY = sy * node.yScale
            for child in node.children { visit(child, x: x, y: y, sx: childSX, sy: childSY) }
        }
        visit(scene, x: 0, y: 0, sx: 1, sy: 1)
        return hasher.finalize()
    }

    // MARK: Art-pixel snapping (opt-in)

    private func snapPositions() {
        savedPositions.removeAll(keepingCapacity: true)
        func visit(_ node: SKNode) {
            for child in node.children {
                let p = child.position
                let snapped = CGPoint(x: p.x.rounded(), y: p.y.rounded())
                if snapped != p {
                    savedPositions.append((child, p))
                    child.position = snapped
                }
                visit(child)
            }
        }
        visit(artRoot)
    }

    private func restorePositions() {
        for (node, position) in savedPositions { node.position = position }
        savedPositions.removeAll(keepingCapacity: true)
    }
}
