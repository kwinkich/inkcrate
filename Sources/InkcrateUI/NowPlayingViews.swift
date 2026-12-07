import InkcrateCore
import InkcratePlayback
import SwiftUI

struct NowPlayingBar: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.inkcrateTheme) private var theme

    var body: some View {
        HStack(spacing: 16) {
            if let item = model.player.current {
                AlbumCoverView(artHash: item.artHash, seed: "\(item.artist)|\(item.album)")
                    .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(theme.ink)
                        .lineLimit(1)
                    Text("\(item.artist) · \(item.album)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(theme.muted)
                        .lineLimit(1)
                }
                .frame(minWidth: 140, maxWidth: 230, alignment: .leading)

                VStack(spacing: 3) {
                    SeekBar(
                        position: model.player.position,
                        duration: model.player.duration
                    ) { model.player.seek(to: $0) }
                    HStack {
                        Text(Format.duration(model.player.position))
                        Spacer()
                        Text(Format.duration(model.player.duration))
                    }
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(theme.muted)
                }

                Transport()
                    .frame(width: 300)

                Button {
                    model.showNowPlaying.toggle()
                } label: {
                    Image(systemName: model.showNowPlaying ? "pin.fill" : "pin")
                        .font(.system(size: 11))
                        .foregroundStyle(model.showNowPlaying ? theme.accent : theme.muted)
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
                .help(model.showNowPlaying ? "Hide mini player" : "Show mini player")
                .accessibilityLabel("Mini player")
            } else {
                Text("NO TRACK")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(1.4)
                    .foregroundStyle(theme.muted)
                Text("Select an album or press ⌘K to find a track.")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(theme.muted)
                Spacer()
                Button("Search") { model.openPalette() }
                    .buttonStyle(DeckButtonStyle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 66)
        .background(theme.panel)
        .overlay(alignment: .top) { Rule() }
    }
}

struct MiniPlayerView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.inkcrateTheme) private var theme
    var close: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionLabel("Now playing")
                Spacer()
                Button {
                    model.showNowPlaying = false
                    close()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(theme.muted)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("Close")
            }

            if let item = model.player.current {
                AlbumCoverView(artHash: item.artHash, seed: "\(item.artist)|\(item.album)")
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(.system(size: 16, weight: .semibold, design: .monospaced))
                        .foregroundStyle(theme.ink)
                        .lineLimit(2)
                    Text(item.artist)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(theme.ink.opacity(0.8))
                        .lineLimit(1)
                    Text(item.album)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(theme.muted)
                        .lineLimit(1)
                }

                VStack(spacing: 3) {
                    SeekBar(
                        position: model.player.position,
                        duration: model.player.duration
                    ) { model.player.seek(to: $0) }
                    HStack {
                        Text(Format.duration(model.player.position))
                        Spacer()
                        Text(Format.duration(model.player.duration))
                    }
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(theme.muted)
                }

                Transport()

                if !model.player.upNext.isEmpty {
                    Rule()
                    VStack(alignment: .leading, spacing: 6) {
                        SectionLabel("Up next")
                        ForEach(model.player.upNext.prefix(3)) { next in
                            HStack(spacing: 8) {
                                Text("›")
                                    .foregroundStyle(theme.muted)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(next.title)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(theme.ink)
                                        .lineLimit(1)
                                    Text(next.artist)
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(theme.muted)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Text(Format.duration(next.duration))
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundStyle(theme.muted)
                            }
                        }
                    }
                }
            } else {
                Spacer()
                EmptyState(
                    seed: "mini-empty",
                    title: "Nothing playing",
                    message: "Pick a track from the shelf.",
                    actionTitle: nil,
                    action: nil
                )
                Spacer()
            }
        }
        .padding(16)
        .frame(width: 360, height: 480, alignment: .top)
        .background(theme.background)
    }
}

public struct MenuBarPlayerView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.inkcrateTheme) private var theme
    @Environment(\.openWindow) private var openWindow

    public init() {}

    private var menuStatus: String {
        if model.isScanning { return "SCANNING" }
        if model.player.isPlaying { return "PLAYING" }
        if model.player.current != nil { return "PAUSED" }
        return "IDLE"
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("INKCRATE")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(2.4)
                    .foregroundStyle(theme.ink)
                Spacer()
                Text(menuStatus)
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(model.player.isPlaying || model.isScanning ? theme.accent : theme.muted)
            }

            Rule()

            if let item = model.player.current {
                HStack(spacing: 10) {
                    AlbumCoverView(artHash: item.artHash, seed: "\(item.artist)|\(item.album)")
                        .frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(theme.ink)
                            .lineLimit(1)
                        Text(item.artist)
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(theme.muted)
                            .lineLimit(1)
                    }
                    Spacer()
                }
                SeekBar(
                    position: model.player.position,
                    duration: model.player.duration
                ) { model.player.seek(to: $0) }
                Transport(compact: true)
            } else {
                Text("Nothing playing")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(theme.muted)
            }

            Rule()

            Button("Open Inkcrate") {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            }
            .buttonStyle(DeckButtonStyle())
            Button(model.player.isPlaying ? "Pause" : "Play") {
                model.player.togglePlayPause()
            }
            .buttonStyle(DeckButtonStyle())
            .disabled(model.player.current == nil)

            Button("Search library  ⌘K") {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
                model.openPalette()
            }
            .buttonStyle(DeckButtonStyle())
            Button("Quit Inkcrate") {
                NSApp.terminate(nil)
            }
            .buttonStyle(DeckButtonStyle())
        }
        .padding(14)
        .frame(width: 320)
        .background(theme.background)
    }
}
