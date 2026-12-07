import InkcrateCore
import InkcrateLibrary
import SwiftUI

struct AlbumTile: View {
    let album: AlbumSummary

    @EnvironmentObject private var model: AppModel
    @Environment(\.inkcrateTheme) private var theme
    @Environment(\.inkcrateQuietMode) private var quietMode
    @State private var hovering = false

    private var seed: String {
        "\(album.artist)|\(album.title)|\(album.year ?? 0)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ZStack(alignment: .bottomLeading) {
                AlbumCoverView(artHash: album.artHash, seed: seed)
                    .aspectRatio(1, contentMode: .fit)
                if hovering {
                    Button {
                        model.play(album: album)
                    } label: {
                        Text("▶ PLAY")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .tracking(0.8)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .foregroundStyle(theme.background)
                            .background(theme.ink)
                    }
                    .buttonStyle(.plain)
                    .padding(10)
                    .accessibilityLabel("Play \(album.title)")
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(album.title)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(theme.ink)
                    .lineLimit(1)
                Text(album.artist)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(theme.muted)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(Format.year(album.year))
                    Text("·")
                    Text(Format.count(album.trackCount, singular: "track", plural: "tracks"))
                    if album.trackCount > 0 {
                        Text("·")
                        Text(Format.totalDuration(album.duration))
                    }
                }
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(theme.muted.opacity(0.85))
                .lineLimit(1)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            model.open(album)
        }
        .onHover { value in
            if quietMode {
                hovering = value
            } else {
                withAnimation(.easeOut(duration: 0.12)) { hovering = value }
            }
        }
        .contextMenu {
            Button("Open") { model.open(album) }
            Button("Play") { model.play(album: album) }
            if !model.playlists.isEmpty {
                Menu("Add to playlist") {
                    ForEach(model.playlists) { playlist in
                        Button(playlist.name) {
                            model.addAlbum(album, to: playlist)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(album.title), \(album.artist), \(album.trackCount) tracks")
        .accessibilityAddTraits(.isButton)
    }
}

struct ShelfView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.inkcrateTheme) private var theme

    private let columns = [
        GridItem(.adaptive(minimum: 158, maximum: 220), spacing: 22, alignment: .top)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if model.isScanning, let progress = model.progress {
                    ScanBanner(progress: progress) { model.cancelScan() }
                }
                if model.albums.isEmpty {
                    EmptyState(
                        seed: "empty-shelf",
                        title: model.rootPath == nil ? "No music folder yet" : "The shelf is empty",
                        message: model.rootPath == nil
                            ? "Pick the folder where your music lives. Inkcrate reads it in place — nothing is copied, uploaded, or phoned home."
                            : "No supported audio files were found. Add MP3, M4A, ALAC, FLAC, WAV, or AIFF files and rescan.",
                        actionTitle: model.rootPath == nil ? "Choose folder" : "Rescan",
                        action: {
                            if model.rootPath == nil {
                                model.chooseFolder()
                            } else {
                                model.startScan()
                            }
                        }
                    )
                    .frame(minHeight: 420)
                } else {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 26) {
                        ForEach(model.albums) { album in
                            AlbumTile(album: album)
                        }
                    }
                }
            }
            .padding(28)
        }
        .background(theme.background)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                SectionLabel("Shelf")
                Text("\(model.albums.count)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(theme.muted)
                Spacer()
                Button("Rescan") { model.startScan() }
                    .buttonStyle(DeckButtonStyle())
                    .disabled(model.rootPath == nil || model.isScanning)
                Button("Choose folder") { model.chooseFolder() }
                    .buttonStyle(DeckButtonStyle())
                Button("Search") { model.openPalette() }
                    .buttonStyle(DeckButtonStyle())
            }
            Rule()
            HStack(spacing: 8) {
                Text(model.rootPath ?? "No folder selected")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(theme.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let status = model.status {
                    Text("·")
                        .foregroundStyle(theme.muted)
                    Text(status)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(theme.muted)
                        .lineLimit(1)
                }
                Spacer()
                if !model.isBootstrapped {
                    Text("opening library…")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(theme.muted)
                }
            }
        }
    }
}
