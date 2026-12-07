import InkcrateCore
import InkcrateLibrary
import SwiftUI

struct TrackListRow: View {
    let track: TrackSummary
    let index: Int
    let onPlay: () -> Void

    @EnvironmentObject private var model: AppModel
    @Environment(\.inkcrateTheme) private var theme
    @State private var hovering = false

    var body: some View {
        Button(action: onPlay) {
            HStack(spacing: 12) {
                Text(Format.trackNumber(disc: track.discNo, track: track.trackNo))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(theme.muted)
                    .frame(width: 38, alignment: .trailing)
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(track.unavailable ? theme.muted : theme.ink)
                        .lineLimit(1)
                    Text(track.artist)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(theme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 20)
                if track.isDuplicate {
                    Text("DUP")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .tracking(0.8)
                        .foregroundStyle(theme.muted)
                }
                if track.unavailable {
                    Text("MISSING")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .tracking(0.8)
                        .foregroundStyle(theme.accent)
                }
                Text(track.format.uppercased())
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(theme.muted)
                    .frame(width: 42, alignment: .trailing)
                Text(Format.duration(track.duration))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(theme.muted)
                    .frame(width: 48, alignment: .trailing)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(hovering ? theme.panel : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(track.unavailable)
        .onHover { hovering = $0 }
        .contextMenu {
            Button("Play") { onPlay() }
                .disabled(track.unavailable)
            if !model.playlists.isEmpty {
                Menu("Add to playlist") {
                    ForEach(model.playlists) { playlist in
                        Button(playlist.name) {
                            model.addTrack(track, to: playlist)
                        }
                    }
                }
            }
        }
        .accessibilityLabel(
            "\(track.title), \(track.artist), \(Format.duration(track.duration))\(track.unavailable ? ", unavailable" : "")"
        )
    }
}

struct AlbumView: View {
    let album: AlbumSummary

    @EnvironmentObject private var model: AppModel
    @Environment(\.inkcrateTheme) private var theme
    @Environment(\.inkcrateQuietMode) private var quietMode

    private var seed: String {
        "\(album.artist)|\(album.title)|\(album.year ?? 0)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Button("← BACK") { model.closeAlbum() }
                    .buttonStyle(DeckButtonStyle())

                HStack(alignment: .top, spacing: 28) {
                    AlbumCoverView(artHash: album.artHash, seed: seed)
                        .frame(width: 230, height: 230)

                    VStack(alignment: .leading, spacing: 10) {
                        SectionLabel("Album")
                        Text(album.title)
                            .font(.system(size: 30, weight: .semibold, design: .monospaced))
                            .foregroundStyle(theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(album.artist)
                            .font(.system(size: 14, design: .monospaced))
                            .foregroundStyle(theme.muted)
                        HStack(spacing: 8) {
                            Text(Format.year(album.year))
                            Text("·")
                            Text(Format.count(album.trackCount, singular: "track", plural: "tracks"))
                            Text("·")
                            Text(Format.totalDuration(album.duration))
                        }
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(theme.muted)

                        HStack(spacing: 10) {
                            Button("Play") { model.play(album: album) }
                                .buttonStyle(DeckButtonStyle(strong: true))
                            Button("Shuffle") {
                                model.player.setShuffled(true)
                                model.play(album: album)
                            }
                            .buttonStyle(DeckButtonStyle())
                        }
                        .padding(.top, 6)
                    }
                    Spacer()
                }

                Rule()

                if model.selectedAlbum?.id == album.id, !model.albumTracks.isEmpty {
                    VStack(spacing: 1) {
                        ForEach(Array(model.albumTracks.enumerated()), id: \.element.id) { index, track in
                            if let label = discHeading(at: index, in: model.albumTracks) {
                                Text(label)
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .tracking(1.2)
                                    .foregroundStyle(theme.muted)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.top, index == 0 ? 4 : 14)
                                    .padding(.bottom, 4)
                                    .accessibilityAddTraits(.isHeader)
                            }
                            TrackListRow(track: track, index: index) {
                                model.play(album: album, startingAt: index)
                            }
                        }
                    }
                } else if model.selectedAlbum?.id == album.id {
                    Text("Loading tracks…")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(theme.muted)
                } else {
                    Text("Open this album to load its tracks.")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(theme.muted)
                }
            }
            .padding(28)
        }
        .background(theme.background)
    }

    /// Shows a disc heading only when the album actually spans more than one disc.
    private func discHeading(at index: Int, in tracks: [TrackSummary]) -> String? {
        let discs = Set(tracks.map { $0.discNo ?? 1 })
        guard discs.count > 1 else { return nil }
        let disc = tracks[index].discNo ?? 1
        if index > 0, (tracks[index - 1].discNo ?? 1) == disc { return nil }
        return "DISC \(disc)"
    }
}
