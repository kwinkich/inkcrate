import InkcrateCore
import InkcrateLibrary
import SwiftUI

struct CommandPaletteView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.inkcrateTheme) private var theme

    var body: some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .onTapGesture { model.closePalette() }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Text("›")
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                        .foregroundStyle(theme.accent)
                    SearchInput(
                        text: $model.paletteQuery,
                        placeholder: "Search tracks, artists, albums…",
                        move: { model.movePalette(by: $0) },
                        submit: { model.submitPalette() },
                        cancel: { model.closePalette() }
                    )
                    .frame(height: 26)
                    KeyHint("esc")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)

                Rule()

                if model.paletteItems.isEmpty {
                    VStack(spacing: 6) {
                        Text(model.paletteQuery.trimmingCharacters(in: .whitespaces).isEmpty
                             ? "Type to search your library"
                             : "No matches")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(theme.muted)
                        Text("Recently played tracks appear when the field is empty.")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(theme.muted.opacity(0.8))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 34)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 1) {
                                ForEach(Array(model.paletteItems.enumerated()), id: \.element.id) { index, item in
                                    itemRow(item, index: index)
                                        .id(item.id)
                                }
                            }
                            .padding(.vertical, 6)
                        }
                        .frame(maxHeight: 320)
                        .onChange(of: model.paletteIndex) { _, newValue in
                            if model.paletteItems.indices.contains(newValue) {
                                withAnimation(.easeOut(duration: 0.1)) {
                                    proxy.scrollTo(model.paletteItems[newValue].id, anchor: .center)
                                }
                            }
                        }
                    }
                }

                Rule()
                HStack(spacing: 14) {
                    hint("↑ ↓", "navigate")
                    hint("↵", "play")
                    hint("esc", "close")
                    Spacer()
                    Text("\(model.paletteItems.count) results")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(theme.muted)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .frame(width: 620)
            .background(theme.panel)
            .overlay(Rectangle().strokeBorder(theme.ink.opacity(0.5), lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 34, y: 16)
            .padding(.bottom, 120)
        }
        .transition(.opacity)
    }

    @ViewBuilder
    private func itemRow(_ item: PaletteItem, index: Int) -> some View {
        switch item {
        case .track(let hit):
            hitRow(hit, index: index, kind: "TRACK")
        case .album(let album):
            labelledRow(
                index: index,
                kind: "ALBUM",
                title: album.title,
                subtitle: album.artist,
                artHash: album.artHash,
                seed: "\(album.artist)|\(album.title)"
            )
        case .playlist(let playlist):
            labelledRow(
                index: index,
                kind: "LIST",
                title: playlist.name,
                subtitle: Format.count(playlist.trackCount, singular: "track", plural: "tracks"),
                artHash: nil,
                seed: playlist.name
            )
        }
    }

    private func hitRow(_ hit: SearchHit, index: Int, kind: String) -> some View {
        let selected = index == model.paletteIndex
        return Button {
            model.paletteIndex = index
            model.submitPalette()
        } label: {
            HStack(spacing: 12) {
                AlbumCoverView(artHash: hit.artHash, seed: "\(hit.artist)|\(hit.album)")
                    .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(hit.title)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(theme.ink)
                        .lineLimit(1)
                    Text("\(hit.artist) · \(hit.album)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(theme.muted)
                        .lineLimit(1)
                }
                Text(kind)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(theme.muted)
                Text(Format.duration(Double(hit.durationMs) / 1_000))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(theme.muted)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(selected ? theme.raised : .clear)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(selected ? theme.accent : .clear)
                    .frame(width: 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func labelledRow(
        index: Int,
        kind: String,
        title: String,
        subtitle: String,
        artHash: String?,
        seed: String
    ) -> some View {
        let selected = index == model.paletteIndex
        return Button {
            model.paletteIndex = index
            model.submitPalette()
        } label: {
            HStack(spacing: 12) {
                AlbumCoverView(artHash: artHash, seed: seed)
                    .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(theme.ink)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(theme.muted)
                        .lineLimit(1)
                }
                Spacer()
                Text(kind)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(theme.muted)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(selected ? theme.raised : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 5) {
            KeyHint(key)
            Text(label)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(theme.muted)
        }
    }
}
