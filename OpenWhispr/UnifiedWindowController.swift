import AppKit
import SwiftUI

// A standard window (not a floating panel). While it's open the app shows in the Dock and
// Cmd+Tab like a regular app; when it closes the app goes back to living in the menu bar.
class UnifiedWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let historyStore: HistoryStore
    private let transcriber: Transcriber  // the app's single, already-loaded speech model
    private static let frameName = "OpenWhisprMainWindow"
    private static let defaultSize = NSSize(width: 860, height: 620)

    init(historyStore: HistoryStore, transcriber: Transcriber) {
        self.historyStore = historyStore
        self.transcriber = transcriber
    }

    var isVisible: Bool {
        window?.isVisible ?? false
    }

    func toggle() {
        if let window, window.isVisible {
            hide()
        } else {
            show()
        }
    }

    func show(onboarding: Bool = false, onOnboardingComplete: (() -> Void)? = nil) {
        present(MainAppView(
            historyStore: historyStore,
            onboardingMode: onboarding,
            onOnboardingComplete: onOnboardingComplete
        ))
    }

    func showNormal() {
        present(MainAppView(historyStore: historyStore))
    }

    func showSettings() {
        present(MainAppView(historyStore: historyStore, initialSelection: .settings))
    }

    func hide() {
        window?.orderOut(nil)
        NSApp.setActivationPolicy(.accessory)
    }

    private func present(_ view: MainAppView) {
        if window == nil {
            createWindow()
        }
        guard let window else { return }

        // Swapping the content view controller resizes the window to the new view's
        // starting size, so keep the current frame and put it back afterwards
        let frame = window.frame
        let controller = NSHostingController(rootView: AnyView(view.environmentObject(transcriber)))
        controller.sizingOptions = []
        window.contentViewController = controller
        window.setFrame(frame, display: false)

        // Repair a too-small remembered size
        let minimum = window.frameRect(forContentRect: NSRect(origin: .zero, size: window.contentMinSize)).size
        if window.frame.width < minimum.width || window.frame.height < minimum.height {
            window.setContentSize(Self.defaultSize)
            window.center()
        }

        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func createWindow() {
        let w = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.defaultSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        w.title = "OpenWhispr"
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.toolbarStyle = .unified
        w.contentMinSize = NSSize(width: 720, height: 520)
        w.isReleasedWhenClosed = false
        w.delegate = self

        // Restore the last size and position; center on first launch
        if !w.setFrameUsingName(Self.frameName) {
            w.center()
        }
        w.setFrameAutosaveName(Self.frameName)

        window = w
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}
