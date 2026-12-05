import AppKit
import ImageIO
import Metal
import OddlyTownCore
import SpriteKit
import UniformTypeIdentifiers

/// `--render-check <folder>`: does the bitmap renderer draw the town the way SpriteKit does?
///
/// For a few fixed towns (phases, seasons, weather, levels) it draws the art at 1 pixel per
/// art pixel twice, once with `SKRenderer` into an offscreen Metal texture and once with
/// `ArtCompositor`, then compares them pixel by pixel. For each town it writes
/// `<name>.png`: SpriteKit on top, the compositor in the middle, and the differences at the
/// bottom (magenta = a channel differs by more than 32, yellow = by 3–32), all at 4×.
/// It also times the compositor. The summary goes to stdout and `summary.txt`.
///
/// Motion is paused, so both see exactly the same node state.
@MainActor
enum RenderCheck {
    static func run(into folder: URL) -> Int32 {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            print("render-check: no Metal device")
            return 1
        }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            print("render-check: can't create \(folder.path): \(error)")
            return 1
        }
        let everything = Set(TownFeature.allCases)
        let levelTwo: Set<TownFeature> = [.youngTree, .picketFence, .wildflowers, .lamppost, .secondResident]
        let decor: [Int: DecorItem] = [0: .bench, 1: .lantern, 2: .flowerBox, 3: .signpost]
        let villageFeatures: Set<TownFeature> = levelTwo.union([.secondHouse, .well, .thirdResident])
        func themed(_ blocks: [TownTheme], _ phase: DayPhase = .day, season: Season = .summer) -> TownSnapshot {
            TownSnapshot(level: 3 + blocks.count, features: villageFeatures, phase: phase, season: season,
                         blocks: ThemePlanner.layout(blocks), backdrops: ThemePlanner.backdrops(blocks),
                         outing: ThemePlanner.leadingTheme(blocks))
        }
        let mixed: [TownTheme] = [.metropolis, .metropolis, .harbor, .metropolis, .harbor, .metropolis, .metropolis]
        var themeTowns: [(String, TownSnapshot)] = [
            ("theme-metropolis-l4", themed([.metropolis])),
            ("theme-metropolis-l7", themed(Array(repeating: .metropolis, count: 4))),
            ("theme-metropolis-night", themed(Array(repeating: .metropolis, count: 7), .night)),
            ("theme-mixed-city-harbor", themed(mixed)),
            ("theme-mixed-boundaries", themed([.metropolis, .harbor, .gardenTown, .castleTown, .boardwalk, .harbor])),
            ("theme-countryside-winter", themed(Array(repeating: .countryside, count: 7), season: .winter)),
        ]
        for theme in TownTheme.allCases {
            themeTowns.append(("theme-\(theme.rawValue)", themed(Array(repeating: theme, count: 7))))
        }
        var building = themed([.metropolis, .harbor])
        building.construction = ThemePlanner.nextLot(after: building.blocks)
        themeTowns.append(("theme-construction", building))

        let towns: [(String, TownSnapshot)] = [
            ("day-summer-level1", TownSnapshot(level: 1, features: [], phase: .day)),
            ("dawn-spring-level2", TownSnapshot(level: 2, features: levelTwo, phase: .dawn, season: .spring)),
            ("day-spring-rain", TownSnapshot(level: 2, features: levelTwo, phase: .day, season: .spring, weather: .rain)),
            ("dusk-autumn-full", TownSnapshot(level: 3, features: everything, phase: .dusk, decor: decor, season: .autumn)),
            ("night-winter-snow", TownSnapshot(level: 3, features: everything, phase: .night, decor: decor,
                                               season: .winter, weather: .snow)),
            ("latenight-summer-full", TownSnapshot(level: 3, features: everything, phase: .night, lateNight: true,
                                                   decor: decor)),
        ] + themeTowns

        var lines = ["Oddly Town render check · SpriteKit vs bitmap compositor · \(device.name)"]
        var worstShare = 0.0
        for (name, snapshot) in towns {
            let scene = TownScene(pixelScale: 1, interactive: false)
            scene.setAnimating(false)
            scene.apply(snapshot)
            let w = Int(TownScene.artSize.width), h = Int(TownScene.artSize.height)
            guard let reference = renderSpriteKit(scene, width: w, height: h, device: device, queue: queue) else {
                lines.append("\(name): SpriteKit render failed")
                continue
            }
            let compositor = ArtCompositor(width: w, height: h)
            let sprites = compositor.sprites(under: scene.world)
            _ = compositor.compose(sprites)
            let ours = compositor.lastPixels

            var minor = 0, major = 0, worst = 0
            var marks = [UInt8](repeating: 0, count: w * h) // 0 same, 1 minor, 2 major
            for i in 0..<(w * h) {
                var d = 0
                for c in 0..<4 { d = max(d, abs(Int(reference[i * 4 + c]) - Int(ours[i * 4 + c]))) }
                worst = max(worst, d)
                if d > 32 { major += 1; marks[i] = 2 } else if d > 2 { minor += 1; marks[i] = 1 }
            }
            let share = Double(major) / Double(w * h) * 100
            worstShare = max(worstShare, share)
            let label = name.padding(toLength: 26, withPad: " ", startingAt: 0)
            lines.append(label + String(format: " %3d sprites  differ >32: %5.2f%% (%4d px)  3–32: %4d px  max %3d",
                                        sprites.count, share, major, minor, worst))
            writeComparison(reference: reference, ours: ours, marks: marks, width: w, height: h,
                            to: folder.appendingPathComponent("\(name).png"))
        }

        // Cost of one bitmap frame on this machine (main thread), full town at night.
        let scene = TownScene(pixelScale: 1, interactive: false)
        scene.setAnimating(false)
        scene.apply(towns[4].1)
        let compositor = ArtCompositor(width: Int(TownScene.artSize.width), height: Int(TownScene.artSize.height))
        var sprites = compositor.sprites(under: scene.world)
        _ = compositor.compose(sprites)
        let rounds = 300
        var start = CACurrentMediaTime()
        for _ in 0..<rounds { sprites = compositor.sprites(under: scene.world) }
        let collect = (CACurrentMediaTime() - start) / Double(rounds) * 1000
        start = CACurrentMediaTime()
        for _ in 0..<rounds { _ = compositor.compose(sprites) }
        let compose = (CACurrentMediaTime() - start) / Double(rounds) * 1000
        lines.append(String(format: "compositor     collect %.3f ms  compose %.3f ms  (%d sprites, avg of %d)",
                            collect, compose, sprites.count, rounds))
        lines.append(String(format: "worst town     %.2f%% of pixels differ by more than 32", worstShare))

        let report = lines.joined(separator: "\n") + "\n"
        print(report, terminator: "")
        try? report.write(to: folder.appendingPathComponent("summary.txt"), atomically: true, encoding: .utf8)
        fflush(stdout)
        return 0
    }

    /// Premultiplied RGBA, top row first.
    private static func renderSpriteKit(_ scene: SKScene, width: Int, height: Int, device: MTLDevice,
                                        queue: MTLCommandQueue) -> [UInt8]? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width, height: height,
                                                                  mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = device.hasUnifiedMemory ? .shared : .managed
        guard let texture = device.makeTexture(descriptor: descriptor), let buffer = queue.makeCommandBuffer() else { return nil }
        let renderer = SKRenderer(device: device)
        renderer.scene = scene
        renderer.ignoresSiblingOrder = false
        renderer.update(atTime: CACurrentMediaTime())
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        renderer.render(withViewport: CGRect(x: 0, y: 0, width: width, height: height), commandBuffer: buffer,
                        renderPassDescriptor: pass)
        if texture.storageMode == .managed, let blit = buffer.makeBlitCommandEncoder() {
            blit.synchronize(resource: texture)
            blit.endEncoding()
        }
        buffer.commit()
        buffer.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        texture.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        return bytes
    }

    private static func image(_ bytes: [UInt8], width: Int, height: Int) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    private static func writeComparison(reference: [UInt8], ours: [UInt8], marks: [UInt8], width w: Int, height h: Int,
                                        to url: URL) {
        var diff = [UInt8](repeating: 0, count: w * h * 4)
        for i in 0..<(w * h) {
            switch marks[i] {
            case 2: diff.replaceSubrange(i * 4..<i * 4 + 4, with: [255, 0, 255, 255])
            case 1: diff.replaceSubrange(i * 4..<i * 4 + 4, with: [255, 220, 0, 255])
            default:
                // Faint copy of the reference so the differences have context.
                let a = UInt8(min(255, Int(reference[i * 4 + 3]) / 3))
                diff.replaceSubrange(i * 4..<i * 4 + 4, with: [reference[i * 4] / 3, reference[i * 4 + 1] / 3,
                                                               reference[i * 4 + 2] / 3, a])
            }
        }
        let zoom = 4, gap = 8
        let panels = [reference, ours, diff].compactMap { image($0, width: w, height: h) }
        let outW = w * zoom, outH = (h * zoom + gap) * panels.count - gap
        guard let context = CGContext(data: nil, width: outW, height: outH, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        context.setFillColor(CGColor(red: 0.35, green: 0.35, blue: 0.38, alpha: 1)) // shows transparent areas
        context.fill(CGRect(x: 0, y: 0, width: outW, height: outH))
        context.interpolationQuality = .none
        for (index, panel) in panels.enumerated() {
            let y = outH - (index + 1) * h * zoom - index * gap
            context.draw(panel, in: CGRect(x: 0, y: y, width: outW, height: h * zoom))
        }
        guard let output = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { return }
        CGImageDestinationAddImage(destination, output, nil)
        CGImageDestinationFinalize(destination)
    }
}
