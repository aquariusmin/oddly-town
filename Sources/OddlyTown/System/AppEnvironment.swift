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
/// - `ODDLY_AMBIENT_RENDERER=timer` draws Ambient with `AmbientRenderView` instead of SpriteKit's own
///   loop (experimental until measured on a real Mac).
/// - `ODDLY_AMBIENT_SNAP=1` rounds positions to whole art pixels when drawing (timer renderer only).
struct AppEnvironment {
    let isDeveloper: Bool
    let timeScale: Double
    let tickInterval: TimeInterval
    let dataDirectory: URL
    let ambientFramesPerSecond: Int
    /// Set by `--measure`.
    let measureSeconds: TimeInterval?
    let showsRenderStats: Bool
    let ambientUsesSKView: Bool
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
            ambientUsesSKView: env["ODDLY_AMBIENT_RENDERER"] != "timer",
            ambientSnapsToArtPixels: env["ODDLY_AMBIENT_SNAP"] == "1"
        )
    }

    /// `--measure` alone → the default; `--measure 120` → 120 s.
    static func parseMeasure(_ arguments: [String]) -> TimeInterval? {
        guard let index = arguments.firstIndex(of: "--measure") else { return nil }
        let next = arguments.index(after: index)
        if next < arguments.endIndex, let seconds = TimeInterval(arguments[next]), seconds > 0 { return seconds }
        return SelfMeasure.defaultDuration
    }
}
