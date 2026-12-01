import AppKit
import SpriteKit

/// Ambient output that never draws with Metal (`ODDLY_AMBIENT_RENDERER=bitmap`).
///
/// The art (everything under `artRoot`) is composited on the CPU by `ArtCompositor` at art
/// resolution, 140 × 60, and handed to a layer that scales it up with nearest filtering.
/// The rest of the scene (the status bubble and the corner tag: shapes and labels) is drawn
/// with Core Graphics at device resolution into a second layer, only when it changes.
///
/// The hash is the list of sprites as they'll be drawn, in whole art pixels, so motion
/// slower than an art pixel per tick doesn't cause a redraw.
@MainActor
final class BitmapFrameOutput: AmbientFrameOutput {
    let layer = CALayer()
    private let artLayer = CALayer()
    private let overlayLayer = CALayer()
    private let scene: SKScene
    private let artRoot: SKNode
    private let compositor: ArtCompositor

    private var viewSize = CGSize.zero
    private var backingScale: CGFloat = 2
    /// Scene points → view points (the scene is aspect-fitted into the view, as `SKView` does).
    private var fit = (k: CGFloat(1), dx: CGFloat(0), dy: CGFloat(0))
    private var layoutKey: [CGFloat] = []

    private var sprites: [ArtCompositor.Sprite] = []
    private var artHash = 0, overlayHash = 0
    private var drawnArtHash: Int?, drawnOverlayHash: Int?

    init(scene: SKScene, artRoot: SKNode, artSize: CGSize) {
        self.scene = scene
        self.artRoot = artRoot
        compositor = ArtCompositor(width: Int(artSize.width), height: Int(artSize.height))
        layer.isOpaque = false
        let noAnimation: [String: any CAAction] = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull(),
                                                   "frame": NSNull(), "hidden": NSNull()]
        for sublayer in [artLayer, overlayLayer] {
            sublayer.isOpaque = false
            sublayer.actions = noAnimation
            sublayer.contentsGravity = .resize
            layer.addSublayer(sublayer)
        }
        artLayer.magnificationFilter = .nearest
        artLayer.minificationFilter = .nearest
    }

    func resize(to size: CGSize, scale: CGFloat) {
        viewSize = size
        backingScale = scale
        layoutKey = []
    }

    func signature() -> Int {
        updateLayoutIfNeeded()
        sprites = compositor.sprites(under: artRoot)
        var art = Hasher()
        art.combine(sprites)
        artHash = art.finalize()
        overlayHash = overlaySignature()
        var hasher = Hasher()
        hasher.combine(artHash)
        hasher.combine(overlayHash)
        hasher.combine(layoutKey)
        return hasher.finalize()
    }

    func draw() -> Bool {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if artHash != drawnArtHash {
            artLayer.contents = compositor.compose(sprites)
            drawnArtHash = artHash
        }
        if overlayHash != drawnOverlayHash {
            overlayLayer.contents = drawOverlay()
            drawnOverlayHash = overlayHash
        }
        CATransaction.commit()
        return true
    }

    func endTick() {}

    // MARK: Layout

    /// Follows the view size and the scene's size and pixel scale (Settings can change it).
    private func updateLayoutIfNeeded() {
        let key = [viewSize.width, viewSize.height, backingScale, scene.size.width, scene.size.height,
                   artRoot.position.x, artRoot.position.y, artRoot.xScale, artRoot.yScale]
        guard key != layoutKey else { return }
        layoutKey = key
        let s = scene.size
        if s.width > 0, s.height > 0, viewSize.width > 0, viewSize.height > 0 {
            let k = min(viewSize.width / s.width, viewSize.height / s.height)
            fit = (k, (viewSize.width - s.width * k) / 2, (viewSize.height - s.height * k) / 2)
        }
        let art = CGRect(x: fit.dx + artRoot.position.x * fit.k, y: fit.dy + artRoot.position.y * fit.k,
                         width: CGFloat(compositor.width) * artRoot.xScale * fit.k,
                         height: CGFloat(compositor.height) * artRoot.yScale * fit.k)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        artLayer.frame = art
        overlayLayer.frame = CGRect(origin: .zero, size: viewSize)
        overlayLayer.contentsScale = backingScale
        CATransaction.commit()
        drawnArtHash = nil
        drawnOverlayHash = nil
    }

    // MARK: Overlay (bubble, tag)

    /// Calls `body` for every visible node outside the art, with its scene position, scale and alpha.
    private func forEachOverlayNode(_ body: (SKNode, CGPoint, CGFloat, CGFloat) -> Void) {
        visitOverlay(scene, x: 0, y: 0, scale: 1, alpha: 1, body)
    }

    private func visitOverlay(_ node: SKNode, x: CGFloat, y: CGFloat, scale: CGFloat, alpha: CGFloat,
                              _ body: (SKNode, CGPoint, CGFloat, CGFloat) -> Void) {
        for child in node.children where child !== artRoot {
            guard !child.isHidden, child.alpha > 0 else { continue }
            let p = CGPoint(x: x + child.position.x * scale, y: y + child.position.y * scale)
            let s = scale * child.xScale, a = alpha * child.alpha
            body(child, p, s, a)
            visitOverlay(child, x: p.x, y: p.y, scale: s, alpha: a, body)
        }
    }

    private func overlaySignature() -> Int {
        var hasher = Hasher()
        forEachOverlayNode { node, p, scale, alpha in
            if let shape = node as? SKShapeNode {
                guard let path = shape.path else { return }
                hasher.combine(path.boundingBox.width)
                hasher.combine(path.boundingBox.height)
                hasher.combine(shape.fillColor)
                hasher.combine(shape.strokeColor)
                hasher.combine(shape.lineWidth)
            } else if let label = node as? SKLabelNode {
                guard let text = label.text, !text.isEmpty else { return }
                hasher.combine(text)
                hasher.combine(label.fontName)
                hasher.combine(label.fontSize)
                hasher.combine(label.fontColor)
                hasher.combine(label.horizontalAlignmentMode.rawValue)
                hasher.combine(label.verticalAlignmentMode.rawValue)
            } else {
                return
            }
            hasher.combine(ObjectIdentifier(node))
            hasher.combine(Int((p.x * 2).rounded()))
            hasher.combine(Int((p.y * 2).rounded()))
            hasher.combine(scale)
            hasher.combine(Int((alpha * 255).rounded()))
        }
        return hasher.finalize()
    }

    /// The bubble and tag at device resolution; nil when neither shows.
    private func drawOverlay() -> CGImage? {
        let width = Int((viewSize.width * backingScale).rounded()), height = Int((viewSize.height * backingScale).rounded())
        guard width > 0, height > 0,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.scaleBy(x: backingScale, y: backingScale)
        var drewSomething = false
        forEachOverlayNode { node, p, scale, alpha in
            let at = CGPoint(x: fit.dx + p.x * fit.k, y: fit.dy + p.y * fit.k)
            let k = scale * fit.k
            if let shape = node as? SKShapeNode, let path = shape.path {
                context.saveGState()
                context.translateBy(x: at.x, y: at.y)
                context.scaleBy(x: k, y: k)
                if shape.fillColor.alphaComponent > 0 {
                    context.addPath(path)
                    context.setFillColor(shape.fillColor.cgColor.copy(alpha: shape.fillColor.alphaComponent * alpha) ?? .clear)
                    context.fillPath()
                }
                if shape.lineWidth > 0, shape.strokeColor.alphaComponent > 0 {
                    context.addPath(path)
                    context.setLineWidth(shape.lineWidth)
                    context.setStrokeColor(shape.strokeColor.cgColor.copy(alpha: shape.strokeColor.alphaComponent * alpha) ?? .clear)
                    context.strokePath()
                }
                context.restoreGState()
                drewSomething = true
            } else if let label = node as? SKLabelNode, let text = label.text, !text.isEmpty {
                let size = label.fontSize * k
                let font = label.fontName.flatMap { NSFont(name: $0, size: size) } ?? NSFont.systemFont(ofSize: size)
                let color = label.fontColor ?? .white
                let attributed = NSAttributedString(string: text, attributes: [
                    .font: font, .foregroundColor: color.withAlphaComponent(color.alphaComponent * alpha),
                ])
                let line = CTLineCreateWithAttributedString(attributed as CFAttributedString)
                var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
                let lineWidth = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
                var x = at.x, y = at.y
                switch label.horizontalAlignmentMode {
                case .center: x -= lineWidth / 2
                case .right: x -= lineWidth
                default: break
                }
                switch label.verticalAlignmentMode {
                case .center: y -= (ascent - descent) / 2
                case .top: y -= ascent
                case .bottom: y += descent
                default: break
                }
                context.textPosition = CGPoint(x: x, y: y)
                CTLineDraw(line, context)
                drewSomething = true
            }
        }
        return drewSomething ? context.makeImage() : nil
    }
}
