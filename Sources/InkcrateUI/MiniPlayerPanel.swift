import AppKit
import SwiftUI

/// Owns the separate always-on-top mini player. It is an `NSPanel` so it can
/// float above other apps without borrowing the main window's lifecycle.
@MainActor
final class MiniPlayerPanelController: NSObject, ObservableObject, NSWindowDelegate {
    private var panel: NSPanel?
    private weak var model: AppModel?
    private var theme: InkcrateTheme = .paper
    private var quiet = false

    func setVisible(_ visible: Bool, model: AppModel) {
        self.model = model
        theme = model.theme(for: currentScheme)
        quiet = model.quietMode
        if visible {
            show()
        } else {
            hide()
        }
    }

    func refreshTheme(_ theme: InkcrateTheme, quiet: Bool) {
        self.theme = theme
        self.quiet = quiet
        if panel?.isVisible == true {
            rebuildContent()
        }
    }

    func hide() {
        panel?.orderOut(nil)
    }

    private var currentScheme: ColorScheme {
        let match = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
        return match == .darkAqua ? .dark : .light
    }

    private func show() {
        if panel == nil {
            makePanel()
        }
        guard let panel else { return }
        rebuildContent()
        panel.orderFrontRegardless()
    }

    private func makePanel() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 480),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.title = "Now Playing"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.setFrameAutosaveName("InkcrateMiniPlayer")
        panel.delegate = self
        panel.center()
        self.panel = panel
    }

    /// Keep the pin state in sync when the user closes the panel with its
    /// traffic-light button.
    func windowWillClose(_ notification: Notification) {
        model?.showNowPlaying = false
    }

    private func rebuildContent() {
        guard let panel, let model else { return }
        let root = MiniPlayerView(close: { [weak self] in self?.hide() })
            .environmentObject(model)
            .environment(\.inkcrateTheme, theme)
            .environment(\.inkcrateQuietMode, quiet)
        let hosting = NSHostingView(rootView: root)
        hosting.frame = NSRect(x: 0, y: 0, width: 360, height: 480)
        panel.contentView = hosting
    }
}
