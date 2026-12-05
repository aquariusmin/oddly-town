import Foundation

/// Launch-time configuration.
///
/// Developer mode (`ODDLY_DEV=1`, `--dev`, or `defaults write <bundle id> OTDeveloperMode -bool YES`)
/// shows the Developer menu, uses a separate data folder so real progress is never touched,
/// ticks every 5 s and speeds time up (`ODDLY_TIME_SCALE`, default 60×).
///
/// Performance checks (work in normal mode too):
/// - `--measure [seconds]` times the app's own CPU and memory, then quits (`SelfMeasure`).
/// - `ODDLY_AMBIENT_FPS=<0–60>` overrides Ambient Mode's frame rate; 0 keeps it paused.
/// - `ODDLY_RENDER_STATS=1` shows SpriteKit's FPS, node, draw and quad counts (SKView renderer only).
/// - `ODDLY_AMBIENT_RENDERER=skview|timer|bitmap` picks how Ambient draws (`AmbientRenderer`).
///   The default is `bitmap` (measured on an M2: 0.93–0.95% CPU vs 3.21% for SKView, #14).
///   Without the environment, `defaults write <bundle id> OTAmbientRenderer skview` switches
///   back to SpriteKit's own loop if the bitmap renderer ever misbehaves on someone's Mac.
/// - `ODDLY_AMBIENT_SNAP=1` rounds positions to whole art pixels when drawing (timer renderer only).
/// - `ODDLY_BITMAP_UPLOAD=image` hands the bitmap renderer's frames to Core Animation as a new
///   `CGImage` each frame instead of writing them into reused IOSurfaces (for A/B measuring).
/// - `--render-check <folder>` draws test scenes with SpriteKit and with the bitmap renderer's
///   compositor, writes both and their difference as PNGs, prints a summary, and quits (`RenderCheck`).
/// How Ambient Mode draws the town.
enum AmbientRenderer: String {
    /// SpriteKit's own render loop (`TownView`). The fallback.
    case skview
    /// `AmbientRenderView` + `MetalFrameOutput`: SpriteKit draws with Metal from a timer.
    case timer
    /// `AmbientRenderView` + `BitmapFrameOutput`: art composited on the CPU, no Metal drawing.
    /// The default: it draws in whole art pixels, so movement steps one art pixel at a time.
    case bitmap

    static let `default` = AmbientRenderer.bitmap

    /// The environment wins, then the `OTAmbientRenderer` default, then `default`.
    static func choose(environment: String?, userDefault: String?) -> AmbientRenderer {
        environment.flatMap(AmbientRenderer.init(rawValue:))
            ?? userDefault.flatMap(AmbientRenderer.init(rawValue:))
            ?? .default
    }
}

struct AppEnvironment {
    let isDeveloper: Bool
    let timeScale: Double
    let tickInterval: TimeInterval
    let dataDirectory: URL
    let ambientFramesPerSecond: Int
    /// Set by `--measure`.
    let measureSeconds: TimeInterval?
    let showsRenderStats: Bool
    let ambientRenderer: AmbientRenderer
    let ambientSnapsToArtPixels: Bool

    static func current() -> AppEnvironment {
        let env = ProcessInfo.processInfo.environment
        let isDeveloper = env["ODDLY_DEV"] == "1"
            || CommandLine.arguments.contains("--dev")
            || UserDefaults.standard.bool(forKey: "OTDeveloperMode")
        let scale = isDeveloper ? max(1, Double(env["ODDLY_TIME_SCALE"] ?? "") ?? 60) : 1
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let folder = isDeveloper ? "OddlyTown-Dev" : "OddlyTown"
        let fps = Int(env["ODDLY_AMBIENT_FPS"] ?? "").map { min(60, max(0, $0)) }
            ?? OverlayWindowController.defaultFramesPerSecond
        return AppEnvironment(
            isDeveloper: isDeveloper,
            timeScale: scale,
            tickInterval: isDeveloper ? 5 : 60,
            dataDirectory: base.appendingPathComponent(folder, isDirectory: true),
            ambientFramesPerSecond: fps,
            measureSeconds: parseMeasure(CommandLine.arguments),
            showsRenderStats: env["ODDLY_RENDER_STATS"] == "1",
            ambientRenderer: AmbientRenderer.choose(environment: env["ODDLY_AMBIENT_RENDERER"],
                                                    userDefault: UserDefaults.standard.string(forKey: "OTAmbientRenderer")),
            ambientSnapsToArtPixels: env["ODDLY_AMBIENT_SNAP"] == "1"
        )
    }

    /// `--render-check <folder>`, or nil.
    static func renderCheckDirectory(_ arguments: [String]) -> URL? {
        guard let index = arguments.firstIndex(of: "--render-check") else { return nil }
        let next = arguments.index(after: index)
        let path = next < arguments.endIndex ? arguments[next] : "render-check"
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    /// `--measure` alone → the default; `--measure 120` → 120 s.
    static func parseMeasure(_ arguments: [String]) -> TimeInterval? {
        guard let index = arguments.firstIndex(of: "--measure") else { return nil }
        let next = arguments.index(after: index)
        if next < arguments.endIndex, let seconds = TimeInterval(arguments[next]), seconds > 0 { return seconds }
        return SelfMeasure.defaultDuration
    }
}
