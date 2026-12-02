import AppKit
import SpriteKit

/// Draws a SpriteKit node tree on the CPU into a small bitmap, one bitmap pixel per art pixel,
/// for the bitmap Ambient renderer (`ODDLY_AMBIENT_RENDERER=bitmap`).
///
/// It covers what the town's art uses: textured and plain-colour sprites, anchor points,
/// scale (including flips), inherited alpha and hiding, `zPosition` with tree order as the
/// tie-break (`ignoresSiblingOrder = false`), and `color` / `colorBlendFactor` tinting,
/// which SpriteKit applies as a multiply, `rgb × ((1 − f) + f × color)`, with the colour in sRGB. Not covered,
/// because the art doesn't use them: rotation, blend modes other than alpha, shaders,
/// effect/crop nodes, and textures cut from an atlas. Labels and shapes are skipped; the
/// view draws those (the status bubble) itself.
///
/// Sprites land on whole art pixels, where SpriteKit places them at 1 point per art pixel;
/// anything finer than an art pixel is gone. Colours are blended
/// as premultiplied 8-bit values, like the GPU does into an 8-bit drawable.
@MainActor
final class ArtCompositor {
    /// One sprite as it will be drawn: whole art pixels, y up from the art's bottom edge.
    struct Sprite: Hashable {
        /// The texture's identity; nil for a plain-colour sprite.
        var texture: ObjectIdentifier?
        var x: Int, y: Int, width: Int, height: Int
        var flipX: Bool, flipY: Bool
        /// 0–255.
        var alpha: UInt8
        /// Per-channel multipliers, 0–256 (256 = unchanged). For plain sprites, the colour (0–255).
        var r: UInt16, g: UInt16, b: UInt16
    }

    let width: Int
    let height: Int

    /// Premultiplied RGBA, top row first.
    private var pixels: [UInt8]
    private var textures: [ObjectIdentifier: TexturePixels] = [:]
    private var entries: [(z: CGFloat, order: Int, sprite: Sprite)] = []
    private var lastColor: (NSColor, (CGFloat, CGFloat, CGFloat, CGFloat))?
    private var convertedColors: [NSColor: (CGFloat, CGFloat, CGFloat, CGFloat)] = [:]
    /// Colour-space conversions since launch (cache misses), for `--measure`.
    private(set) var colorConversions = 0

    private struct TexturePixels {
        /// Held so the identifier can't be reused by a new texture.
        let texture: SKTexture
        let width: Int
        let height: Int
        /// Premultiplied RGBA, top row first.
        let bytes: [UInt8]
    }

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        pixels = [UInt8](repeating: 0, count: width * height * 4)
    }

    // MARK: Collect

    /// Everything visible under `root`, in drawing order. Positions are in `root`'s own
    /// coordinates (its position and scale are ignored): for the town, art pixels.
    func sprites(under root: SKNode) -> [Sprite] {
        collect(under: root)
        sortCollected()
        return entries.map { $0.sprite }
    }

    /// Step 1 of `sprites(under:)`: walks the tree, in tree order.
    func collect(under root: SKNode) {
        entries.removeAll(keepingCapacity: true)
        guard !root.isHidden, root.alpha > 0 else { return }
        var order = 0
        func visit(_ node: SKNode, x: CGFloat, y: CGFloat, sx: CGFloat, sy: CGFloat, alpha: CGFloat, z: CGFloat) {
            for child in node.children {
                guard !child.isHidden, child.alpha > 0 else { continue }
                let cx = x + child.position.x * sx
                let cy = y + child.position.y * sy
                let ca = alpha * child.alpha
                let cz = z + child.zPosition
                let csx = sx * child.xScale, csy = sy * child.yScale
                if let sprite = child as? SKSpriteNode, let entry = makeSprite(sprite, x: cx, y: cy, sx: csx, sy: csy, alpha: ca) {
                    entries.append((cz, order, entry))
                    order += 1
                }
                visit(child, x: cx, y: cy, sx: csx, sy: csy, alpha: ca, z: cz)
            }
        }
        visit(root, x: 0, y: 0, sx: 1, sy: 1, alpha: root.alpha, z: 0)
    }

    /// Step 2: puts the collected sprites in drawing order.
    func sortCollected() {
        entries.sort { $0.z != $1.z ? $0.z < $1.z : $0.order < $1.order }
    }

    /// Step 3: whether the sorted sprites differ from `sprites`; if so, copies them into it.
    /// No allocation when nothing changed.
    func updateIfChanged(_ sprites: inout [Sprite]) -> Bool {
        if sprites.count == entries.count {
            var same = true
            for i in entries.indices where entries[i].sprite != sprites[i] { same = false; break }
            if same { return false }
        }
        sprites = entries.map { $0.sprite }
        return true
    }

    /// Whether `SKSpriteNode.size` already includes the node's own scale (checked once, at runtime).
    private static let sizeIncludesScale: Bool = {
        let probe = SKSpriteNode(color: .clear, size: CGSize(width: 2, height: 2))
        probe.xScale = 3
        return abs(probe.size.width - 6) < 0.01
    }()

    private func makeSprite(_ node: SKSpriteNode, x: CGFloat, y: CGFloat, sx: CGFloat, sy: CGFloat, alpha: CGFloat) -> Sprite? {
        var base = node.size
        if Self.sizeIncludesScale {
            base.width = node.xScale != 0 ? base.width / node.xScale : 0
            base.height = node.yScale != 0 ? base.height / node.yScale : 0
        }
        let w = abs(base.width) * sx, h = abs(base.height) * sy
        guard w != 0, h != 0 else { return nil }
        // Edges in whole art pixels. Half a pixel rounds up, which is where SpriteKit puts a
        // sprite at 1 point per art pixel (checked with `--render-check`).
        let left = x - node.anchorPoint.x * w, bottom = y - node.anchorPoint.y * h
        func edge(_ v: CGFloat) -> Int { Int((v + 0.5).rounded(.down)) }
        let x0 = edge(min(left, left + w)), x1 = edge(max(left, left + w))
        let y0 = edge(min(bottom, bottom + h)), y1 = edge(max(bottom, bottom + h))
        guard x1 > x0, y1 > y0, x1 > 0, y1 > 0, x0 < width, y0 < height else { return nil }

        let a = UInt8((min(max(alpha, 0), 1) * 255).rounded())
        guard a > 0 else { return nil }
        if let texture = node.texture {
            cache(texture)
            let f = min(max(node.colorBlendFactor, 0), 1)
            // Untinted (most sprites by day): the colour doesn't matter, so don't fetch it.
            guard f > 0 else {
                return Sprite(texture: ObjectIdentifier(texture), x: x0, y: y0, width: x1 - x0, height: y1 - y0,
                              flipX: w < 0, flipY: h < 0, alpha: a, r: 256, g: 256, b: 256)
            }
            let (cr, cg, cb, _) = components(node.color)
            func multiplier(_ c: CGFloat) -> UInt16 { UInt16(((1 - f + f * c) * 256).rounded()) }
            return Sprite(texture: ObjectIdentifier(texture), x: x0, y: y0, width: x1 - x0, height: y1 - y0,
                          flipX: w < 0, flipY: h < 0, alpha: a,
                          r: multiplier(cr), g: multiplier(cg), b: multiplier(cb))
        }
        let (cr, cg, cb, ca) = components(node.color)
        let plainAlpha = UInt8((min(max(alpha * ca, 0), 1) * 255).rounded())
        guard plainAlpha > 0 else { return nil }
        func channel(_ c: CGFloat) -> UInt16 { UInt16((min(max(c, 0), 1) * 255).rounded()) }
        return Sprite(texture: nil, x: x0, y: y0, width: x1 - x0, height: y1 - y0, flipX: false, flipY: false,
                      alpha: plainAlpha, r: channel(cr), g: channel(cg), b: channel(cb))
    }

    /// RGBA of a colour in sRGB. SpriteKit converts to sRGB before tinting: the night tint,
    /// calibrated (0.16, 0.2, 0.42), multiplies like (0.21, 0.27, 0.48) (checked with `--render-check`).
    private func components(_ color: NSColor) -> (CGFloat, CGFloat, CGFloat, CGFloat) {
        if let cached = lastColor, cached.0 === color { return cached.1 }
        // The getter can hand back a new object for the same colour every time, so look it up
        // by value too: converting colour spaces is the expensive part.
        if let value = convertedColors[color] {
            lastColor = (color, value)
            return value
        }
        let rgb = color.usingColorSpace(.sRGB) ?? color.usingColorSpace(.deviceRGB)
        var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1, a: CGFloat = 1
        rgb?.getRed(&r, green: &g, blue: &b, alpha: &a)
        let value = (r, g, b, a)
        // A tint fading over 3 s passes through many colours; keep the cache small.
        if convertedColors.count >= 64 { convertedColors.removeAll(keepingCapacity: true) }
        convertedColors[color] = value
        colorConversions += 1
        lastColor = (color, value)
        return value
    }

    // MARK: Textures

    private func cache(_ texture: SKTexture) {
        let id = ObjectIdentifier(texture)
        if textures[id] != nil { return }
        let image = texture.cgImage()
        let w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        if w > 0, h > 0 {
            bytes.withUnsafeMutableBytes { buffer in
                guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                              bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
                context.interpolationQuality = .none
                context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
        }
        textures[id] = TexturePixels(texture: texture, width: w, height: h, bytes: bytes)
    }

    // MARK: Compose

    /// Draws `sprites` (from `sprites(under:)`) into a fresh, transparent bitmap.
    func compose(_ sprites: [Sprite]) -> CGImage? {
        composePixels(sprites)
        return makeImage()
    }

    /// Draws `sprites` into `pixels` (premultiplied RGBA, top row first).
    func composePixels(_ sprites: [Sprite]) {
        let w = width, h = height
        pixels.withUnsafeMutableBufferPointer { dst in
            dst.update(repeating: 0)
            for sprite in sprites {
                if let id = sprite.texture, let source = textures[id] {
                    source.bytes.withUnsafeBufferPointer { src in
                        Self.blit(sprite, from: src, width: source.width, height: source.height, into: dst, width: w, height: h)
                    }
                } else if sprite.texture == nil {
                    Self.fill(sprite, into: dst, width: w, height: h)
                }
            }
        }
    }

    /// The last `composePixels` as an image (copies the pixels).
    func makeImage() -> CGImage? {
        let w = width, h = height
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    /// Premultiplied RGBA of the last `compose`, top row first (for `--render-check`).
    var lastPixels: [UInt8] { pixels }

    /// Copies the last `composePixels` into a 32-bit buffer, top row first, as BGRA
    /// (`swapsRedBlue`, the IOSurface layout) or RGBA.
    func copyPixels(into base: UnsafeMutableRawPointer, bytesPerRow: Int, swapsRedBlue: Bool) {
        let w = width
        pixels.withUnsafeBufferPointer { src in
            for y in 0..<height {
                let row = base.advanced(by: y * bytesPerRow).assumingMemoryBound(to: UInt8.self)
                let start = y * w * 4
                guard swapsRedBlue else {
                    row.update(from: src.baseAddress! + start, count: w * 4)
                    continue
                }
                for x in 0..<w {
                    let i = start + x * 4, o = x * 4
                    row[o] = src[i + 2]; row[o + 1] = src[i + 1]; row[o + 2] = src[i]; row[o + 3] = src[i + 3]
                }
            }
        }
    }

    private static func blit(_ s: Sprite, from src: UnsafeBufferPointer<UInt8>, width sw: Int, height sh: Int,
                             into dst: UnsafeMutableBufferPointer<UInt8>, width w: Int, height h: Int) {
        guard sw > 0, sh > 0 else { return }
        let x0 = max(s.x, 0), x1 = min(s.x + s.width, w)
        let y0 = max(s.y, 0), y1 = min(s.y + s.height, h)
        guard x0 < x1, y0 < y1 else { return }
        let alpha = Int(s.alpha), mr = Int(s.r), mg = Int(s.g), mb = Int(s.b)
        let tinted = mr != 256 || mg != 256 || mb != 256
        for y in y0..<y1 {
            // Nearest texel: row j of the sprite (from its bottom) samples the texel under its centre.
            var sj = ((y - s.y) * 2 + 1) * sh / (s.height * 2)
            if s.flipY { sj = sh - 1 - sj }
            let srcRow = (sh - 1 - sj) * sw * 4
            let dstRow = (h - 1 - y) * w * 4
            for x in x0..<x1 {
                var si = ((x - s.x) * 2 + 1) * sw / (s.width * 2)
                if s.flipX { si = sw - 1 - si }
                let p = srcRow + si * 4
                var sa = Int(src[p + 3])
                if sa == 0 { continue }
                var sr = Int(src[p]), sg = Int(src[p + 1]), sb = Int(src[p + 2])
                if tinted {
                    sr = min(255, (sr * mr + 128) >> 8)
                    sg = min(255, (sg * mg + 128) >> 8)
                    sb = min(255, (sb * mb + 128) >> 8)
                }
                if alpha != 255 {
                    sr = (sr * alpha + 127) / 255
                    sg = (sg * alpha + 127) / 255
                    sb = (sb * alpha + 127) / 255
                    sa = (sa * alpha + 127) / 255
                    if sa == 0 { continue }
                }
                over(sr, sg, sb, sa, at: dstRow + x * 4, in: dst)
            }
        }
    }

    private static func fill(_ s: Sprite, into dst: UnsafeMutableBufferPointer<UInt8>, width w: Int, height h: Int) {
        let x0 = max(s.x, 0), x1 = min(s.x + s.width, w)
        let y0 = max(s.y, 0), y1 = min(s.y + s.height, h)
        guard x0 < x1, y0 < y1 else { return }
        let a = Int(s.alpha)
        let r = (Int(s.r) * a + 127) / 255, g = (Int(s.g) * a + 127) / 255, b = (Int(s.b) * a + 127) / 255
        for y in y0..<y1 {
            let row = (h - 1 - y) * w * 4
            for x in x0..<x1 { over(r, g, b, a, at: row + x * 4, in: dst) }
        }
    }

    /// Premultiplied "source over".
    @inline(__always)
    private static func over(_ r: Int, _ g: Int, _ b: Int, _ a: Int, at i: Int, in dst: UnsafeMutableBufferPointer<UInt8>) {
        if a == 255 {
            dst[i] = UInt8(r); dst[i + 1] = UInt8(g); dst[i + 2] = UInt8(b); dst[i + 3] = 255
            return
        }
        let keep = 255 - a
        dst[i] = UInt8(min(255, r + (Int(dst[i]) * keep + 127) / 255))
        dst[i + 1] = UInt8(min(255, g + (Int(dst[i + 1]) * keep + 127) / 255))
        dst[i + 2] = UInt8(min(255, b + (Int(dst[i + 2]) * keep + 127) / 255))
        dst[i + 3] = UInt8(min(255, a + (Int(dst[i + 3]) * keep + 127) / 255))
    }
}
