import AppKit
import InkcrateCore
import InkcrateUI
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

@main
struct InkcrateApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup("Inkcrate", id: "main") {
            RootView()
                .environmentObject(model)
                .frame(minWidth: 980, minHeight: 620)
        }
        .defaultSize(width: 1220, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Playback") {
                Button("Play / Pause") { model.apply(.playPause) }
                Button("Next Track") { model.apply(.nextTrack) }
                    .keyboardShortcut(.rightArrow, modifiers: .command)
                Button("Previous Track") { model.apply(.previousTrack) }
                    .keyboardShortcut(.leftArrow, modifiers: .command)
                Divider()
                Button("Search Library…") { model.openPalette() }
                    .keyboardShortcut("k", modifiers: .command)
                Button("Toggle Mini Player") { model.apply(.toggleNowPlaying) }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                Button("Toggle Quiet Mode") { model.apply(.toggleQuietMode) }
                Divider()
                Button("Choose Music Folder…") { model.chooseFolder() }
                Button("Rescan Library") { model.startScan() }
                    .disabled(model.rootPath == nil || model.isScanning)
                Button("Settings…") { model.showSettings = true }
                    .keyboardShortcut(",", modifiers: .command)
            }
        }

        MenuBarExtra {
            MenuBarPlayerView()
                .environmentObject(model)
        } label: {
            Image(systemName: model.player.isPlaying ? "play.square.fill" : "square.stack")
                .accessibilityLabel("Inkcrate")
        }
        .menuBarExtraStyle(.window)
    }
}
