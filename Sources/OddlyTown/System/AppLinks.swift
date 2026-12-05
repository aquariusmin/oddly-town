import Foundation

/// Web pages the app can open in the browser. The app has no network code of its own:
/// these are only handed to `NSWorkspace.open`.
enum AppLinks {
    /// Ko-fi: donations go first to the Apple Developer Program, for notarized builds.
    static let support = URL(string: "https://ko-fi.com/oddlytown")!
}
