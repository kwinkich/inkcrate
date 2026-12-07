import InkcrateCore
import InkcrateLibrary
import SwiftUI

struct SidebarView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.inkcrateTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            brand
            Rule()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    section(title: "Library") {
                        ForEach(AppModel.Section.allCases) { item in
                            row(for: item)
                        }
                    }
                    if !model.playlists.isEmpty {
                        section(title: "Playlists") {
                            ForEach(model.playlists) { playlist in
                                playlistRow(playlist)
                            }
                        }
                    }
                }
                .padding(14)
            }
            Rule()
            footer
        }
        .background(theme.panel)
        .frame(minWidth: 196, idealWidth: 212, maxWidth: 260)
    }

    private var brand: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("INKCRATE")
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .tracking(4)
                .foregroundStyle(theme.ink)
            Text("local music player")
                .font(.system(size: 9, design: .monospaced))
                .tracking(1.2)
                .foregroundStyle(theme.muted)
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
        .padding(.bottom, 14)
        .accessibilityElement(children: .combine)
    }

    private func section<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            SectionLabel(title)
                .padding(.horizontal, 8)
                .padding(.bottom, 4)
            content()
        }
    }

    private func row(for item: AppModel.Section) -> some View {
        let selected = model.section == item
        return Button {
            model.select(item)
        } label: {
            HStack(spacing: 9) {
                Text(item.marker)
                    .font(.system(size: 11, design: .monospaced))
                    .frame(width: 14)
                    .foregroundStyle(selected ? theme.ink : theme.muted)
                Text(item.title.uppercased())
                    .font(.system(size: 11, weight: selected ? .bold : .medium, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(selected ? theme.ink : theme.muted)
                Spacer(minLength: 4)
                if item == .albums {
                    count(model.albums.count)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background(selected ? theme.raised : .clear)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(selected ? theme.accent : .clear)
                    .frame(width: 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func playlistRow(_ playlist: PlaylistSummary) -> some View {
        let selected = model.selectedPlaylist?.id == playlist.id && model.section == .playlists
        return Button {
            model.open(playlist)
            model.section = .playlists
        } label: {
            HStack(spacing: 9) {
                Text("≡")
                    .font(.system(size: 11, design: .monospaced))
                    .frame(width: 14)
                    .foregroundStyle(theme.muted)
                Text(playlist.name)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(selected ? theme.ink : theme.muted)
                    .lineLimit(1)
                Spacer(minLength: 4)
                count(playlist.trackCount)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(selected ? theme.raised : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func count(_ value: Int) -> some View {
        Text("\(value)")
            .font(.system(size: 9, design: .monospaced))
            .foregroundStyle(theme.muted.opacity(0.8))
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if model.isScanning {
                HStack(spacing: 6) {
                    Text("●")
                        .font(.system(size: 8))
                        .foregroundStyle(theme.accent)
                    Text("SCANNING")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .tracking(1)
                        .foregroundStyle(theme.accent)
                }
            } else if let status = model.status {
                Text(status)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(theme.muted)
                    .lineLimit(2)
            } else {
                Text(model.rootPath == nil ? "No folder" : "Ready")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(theme.muted)
            }
            Text("MIT · no network · no telemetry")
                .font(.system(size: 8, design: .monospaced))
                .foregroundStyle(theme.muted.opacity(0.7))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
