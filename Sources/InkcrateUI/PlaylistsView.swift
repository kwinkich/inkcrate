import InkcrateCore
import InkcrateLibrary
import SwiftUI

struct PlaylistsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.inkcrateTheme) private var theme

    @State private var newName = ""
    @State private var renaming: PlaylistSummary?
    @State private var renameText = ""
    @State private var pendingDelete: PlaylistSummary?

    var body: some View {
        if let playlist = model.selectedPlaylist, model.section == .playlists {
            detail(playlist)
        } else {
            overview
        }
    }

    private var overview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    SectionLabel("Playlists")
                    Text("\(model.playlists.count)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(theme.muted)
                    Spacer()
                }
                Rule()

                HStack(spacing: 8) {
                    TextField("New playlist name", text: $newName)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, design: .monospaced))
                        .padding(8)
                        .background(theme.panel)
                        .overlay(Rectangle().strokeBorder(theme.rule, lineWidth: 1))
                        .onSubmit(create)
                    Button("Create") { create() }
                        .buttonStyle(DeckButtonStyle(strong: true))
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                if !model.recentTracks.isEmpty {
                    SectionLabel("Recently played")
                    VStack(spacing: 1) {
                        ForEach(model.recentTracks.prefix(8)) { hit in
                            Button {
                                model.play(hit: hit)
                            } label: {
                                HStack {
                                    Text(hit.title)
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundStyle(theme.ink)
                                    Spacer()
                                    Text(hit.artist)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(theme.muted)
                                }
                                .padding(.vertical, 6)
                                .padding(.horizontal, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Rule()
                }

                if model.playlists.isEmpty {
                    Text("No playlists yet. Create one, then add albums or tracks from their context menus or the album screen.")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(theme.muted)
                        .frame(maxWidth: 520, alignment: .leading)
                        .padding(.top, 8)
                } else {
                    VStack(spacing: 1) {
                        ForEach(model.playlists) { playlist in
                            playlistRow(playlist)
                        }
                    }
                }
            }
            .padding(28)
        }
        .background(theme.background)
        .sheet(item: $renaming) { target in
            editSheet(target)
        }
        .confirmationDialog(
            "Delete “\(pendingDelete?.name ?? "playlist")”?",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let pendingDelete {
                    model.deletePlaylist(pendingDelete)
                }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("Tracks stay in the library. This only removes the playlist.")
        }
    }

    private func playlistRow(_ playlist: PlaylistSummary) -> some View {
        HStack(spacing: 12) {
            Button {
                model.open(playlist)
                model.section = .playlists
            } label: {
                HStack(spacing: 12) {
                    Text("≡")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(theme.muted)
                    Text(playlist.name)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(theme.ink)
                    Spacer()
                    Text(Format.count(playlist.trackCount, singular: "track", plural: "tracks"))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(theme.muted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.vertical, 9)
            .padding(.horizontal, 10)

            Menu {
                Button("Open") { model.open(playlist) }
                Button("Play") { model.play(playlist: playlist) }
                Button("Export M3U8…") { model.exportPlaylist(playlist) }
                Button("Rename…") {
                    renaming = playlist
                    renameText = playlist.name
                }
                Divider()
                Button("Delete", role: .destructive) { pendingDelete = playlist }
            } label: {
                Text("···")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(theme.muted)
                    .padding(.horizontal, 8)
            }
            .menuStyle(.borderlessButton)
            .frame(width: 34)
        }
        .background(theme.panel.opacity(0.4))
        .overlay(alignment: .bottom) { Rule() }
    }

    private func editSheet(_ playlist: PlaylistSummary) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("RENAME PLAYLIST")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .tracking(1.4)
                .foregroundStyle(theme.ink)
            TextField("Name", text: $renameText)
                .textFieldStyle(.plain)
                .font(.system(size: 13, design: .monospaced))
                .padding(8)
                .background(theme.background)
                .overlay(Rectangle().strokeBorder(theme.rule, lineWidth: 1))
            HStack {
                Spacer()
                Button("Cancel") { renaming = nil }
                    .buttonStyle(DeckButtonStyle())
                Button("Save") {
                    model.renamePlaylist(playlist, to: renameText)
                    renaming = nil
                }
                .buttonStyle(DeckButtonStyle(strong: true))
                .disabled(renameText.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 380)
        .background(theme.panel)
        .environment(\.inkcrateTheme, theme)
    }

    private func detail(_ playlist: PlaylistSummary) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Button("← BACK") { model.selectedPlaylist = nil }
                    .buttonStyle(DeckButtonStyle())

                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        SectionLabel("Playlist")
                        Text(playlist.name)
                            .font(.system(size: 30, weight: .semibold, design: .monospaced))
                            .foregroundStyle(theme.ink)
                    }
                    Spacer()
                }
                HStack(spacing: 10) {
                    Button("Play") { model.play(playlist: playlist) }
                        .buttonStyle(DeckButtonStyle(strong: true))
                    Button("Shuffle") {
                        model.player.setShuffled(true)
                        model.play(playlist: playlist)
                    }
                    .buttonStyle(DeckButtonStyle())
                    Button("Export M3U8") { model.exportPlaylist(playlist) }
                        .buttonStyle(DeckButtonStyle())
                    Spacer()
                    Text(Format.count(model.playlistTracks.count, singular: "track", plural: "tracks"))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(theme.muted)
                }
                Rule()

                if model.playlistTracks.isEmpty {
                    Text("This playlist is empty. Add tracks from an album or the search palette.")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(theme.muted)
                } else {
                    VStack(spacing: 1) {
                        ForEach(Array(model.playlistTracks.enumerated()), id: \.element.id) { index, track in
                            PlaylistTrackRow(
                                track: track,
                                index: index,
                                playlist: playlist,
                                play: { model.play(playlist: playlist, startingAt: index) }
                            )
                        }
                    }
                }
            }
            .padding(28)
        }
        .background(theme.background)
    }

    private func create() {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        model.createPlaylist(name: trimmed)
        newName = ""
    }
}

private struct PlaylistTrackRow: View {
    let track: TrackSummary
    let index: Int
    let playlist: PlaylistSummary
    let play: () -> Void

    @EnvironmentObject private var model: AppModel
    @Environment(\.inkcrateTheme) private var theme
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 12) {
            Text(String(format: "%02d", index + 1))
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(theme.muted)
                .frame(width: 30, alignment: .trailing)
            Button(action: play) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(track.unavailable ? theme.muted : theme.ink)
                        .lineLimit(1)
                    Text("\(track.artist) · \(track.album)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(theme.muted)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(track.unavailable)

            Text(Format.duration(track.duration))
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(theme.muted)
                .frame(width: 46, alignment: .trailing)

            Menu {
                Button("Play") { play() }
                Button("Move up") {
                    model.movePlaylistTrack(playlist, from: index, to: max(0, index - 1))
                }
                .disabled(index == 0)
                Button("Move down") {
                    model.movePlaylistTrack(playlist, from: index, to: index + 1)
                }
                Divider()
                Button("Remove", role: .destructive) {
                    model.removeTrack(track, from: playlist)
                }
            } label: {
                Text("···")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(theme.muted)
                    .padding(.horizontal, 6)
            }
            .menuStyle(.borderlessButton)
            .frame(width: 30)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(hovering ? theme.panel : .clear)
        .onHover { hovering = $0 }
    }
}
