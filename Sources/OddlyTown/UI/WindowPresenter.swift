import AppKit
import SwiftUI

/// Opens one regular window per id for the SwiftUI screens (Status, Settings).
@MainActor
final class WindowPresenter {
    private var windows: [String: NSWindow] = [:]

    /// `closable: false` leaves only the window's own buttons to dismiss it (the Welcome).
    func show<Content: View>(id: String, title: String, closable: Bool = true, content: () -> Content) {
        NSApp.activate()
        if let window = windows[id] {
            window.makeKeyAndOrderFront(nil)
            return
        }
        let host = NSHostingController(rootView: content())
        host.sizingOptions = .preferredContentSize
        let window = NSWindow(contentViewController: host)
        window.title = title
        window.styleMask = closable ? [.titled, .closable] : [.titled]
        window.isReleasedWhenClosed = false
        window.center()
        windows[id] = window
        window.makeKeyAndOrderFront(nil)
    }

    func close(id: String) {
        windows[id]?.close()
        windows[id] = nil
    }
}
