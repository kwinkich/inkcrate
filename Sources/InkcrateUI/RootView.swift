import AppKit
import InkcrateCore
import SwiftUI
import UniformTypeIdentifiers

public struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow
    @StateObject private var panel = MiniPlayerPanelController()
    @State private var keyMonitor: Any?

    public init() {}

    private var theme: InkcrateTheme {
        model.theme(for: scheme)
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                SidebarView()
                Rectangle()
                    .fill(theme.rule)
                    .frame(width: 1)
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            NowPlayingBar()
        }
        .background(theme.background)
        .environment(\.inkcrateTheme, theme)
        .environment(\.inkcrateQuietMode, model.quietMode || reduceMotion)
        // Native controls (text fields, menus) draw with the window appearance,
        // not the SwiftUI colours. Keep them in step with the chosen theme so a
        // paper window on a dark Mac does not get white text and placeholders.
        .preferredColorScheme(theme.isDark ? .dark : .light)
        .overlay {
            if model.showPalette {
                CommandPaletteView()
                    .environment(\.inkcrateTheme, theme)
            }
        }
        .sheet(isPresented: $model.showSettings) {
            SettingsView()
                .environmentObject(model)
                .environment(\.inkcrateTheme, theme)
                .environment(\.inkcrateQuietMode, model.quietMode || reduceMotion)
        }
        .alert(
            "Inkcrate",
            isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .onAppear {
            installKeyMonitor()
            panel.setVisible(model.showNowPlaying, model: model)
        }
        .onDisappear {
            removeKeyMonitor()
        }
        .onChange(of: model.showNowPlaying) { _, visible in
            panel.setVisible(visible, model: model)
        }
        .onChange(of: model.themeName) { _, _ in
            panel.refreshTheme(theme, quiet: model.quietMode)
        }
        .onChange(of: model.quietMode) { _, quiet in
            panel.refreshTheme(theme, quiet: quiet)
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in
                    model.adoptDropped(url)
                }
            }
            return true
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.section {
        case .shelf:
            ShelfView()
        case .albums:
            AlbumsView()
        case .artists:
            ArtistsView()
        case .playlists:
            PlaylistsView()
        case .folders:
            FoldersView()
        }
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard !model.showPalette, !model.showSettings else { return event }
            let isEditing = NSApp.keyWindow?.firstResponder is NSTextView
            var modifiers: KeyModifiers = []
            if event.modifierFlags.contains(.command) { modifiers.insert(.command) }
            if event.modifierFlags.contains(.option) { modifiers.insert(.option) }
            if event.modifierFlags.contains(.shift) { modifiers.insert(.shift) }
            if event.modifierFlags.contains(.control) { modifiers.insert(.control) }
            guard let action = PlaybackKeys.action(
                keyCode: event.keyCode,
                modifiers: modifiers,
                isTextEditing: isEditing
            ) else {
                return event
            }
            model.apply(action)
            return nil
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
        keyMonitor = nil
    }
}
