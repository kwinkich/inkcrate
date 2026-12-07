import InkcrateCore
import InkcrateLibrary
import SwiftUI

struct AlbumsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.inkcrateTheme) private var theme

    private let columns = [
        GridItem(.adaptive(minimum: 158, maximum: 220), spacing: 22, alignment: .top)
    ]

    var body: some View {
        if let album = model.selectedAlbum, model.section == .albums {
            AlbumView(album: album)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .firstTextBaseline) {
                        SectionLabel("Albums")
                        Text("\(model.albums.count)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(theme.muted)
                        Spacer()
                        Button("Search") { model.openPalette() }
                            .buttonStyle(DeckButtonStyle())
                    }
                    Rule()
                    if model.albums.isEmpty {
                        EmptyState(
                            seed: "albums-empty",
                            title: "No albums yet",
                            message: "Index a folder to see albums here.",
                            actionTitle: "Choose folder",
                            action: { model.chooseFolder() }
                        )
                        .frame(minHeight: 360)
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
    }
}

struct ArtistsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.inkcrateTheme) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    SectionLabel("Artists")
                    Text("\(model.artistGroups.count)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(theme.muted)
                    Spacer()
                    Button("Search") { model.openPalette() }
                        .buttonStyle(DeckButtonStyle())
                }
                Rule()
                if model.artistGroups.isEmpty {
                    EmptyState(
                        seed: "artists-empty",
                        title: "No artists yet",
                        message: "Artists appear after a folder is indexed.",
                        actionTitle: "Choose folder",
                        action: { model.chooseFolder() }
                    )
                    .frame(minHeight: 360)
                } else {
                    LazyVStack(alignment: .leading, spacing: 22) {
                        ForEach(model.artistGroups) { group in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    Text(group.artist)
                                        .font(.system(size: 15, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(theme.ink)
                                    Text("\(group.albums.count)")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(theme.muted)
                                    Spacer()
                                }
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(alignment: .top, spacing: 16) {
                                        ForEach(group.albums) { album in
                                            AlbumTile(album: album)
                                                .frame(width: 148)
                                        }
                                    }
                                    .padding(.bottom, 4)
                                }
                            }
                        }
                    }
                }
            }
            .padding(28)
        }
        .background(theme.background)
    }
}
