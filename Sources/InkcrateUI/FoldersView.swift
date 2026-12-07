import InkcrateCore
import InkcrateLibrary
import SwiftUI

struct FoldersView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.inkcrateTheme) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    SectionLabel("Folders")
                    Spacer()
                }
                Rule()

                VStack(alignment: .leading, spacing: 12) {
                    Text("MUSIC FOLDER")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .tracking(1.4)
                        .foregroundStyle(theme.muted)
                    Text(model.rootPath ?? "No folder selected")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(theme.ink)
                        .textSelection(.enabled)
                        .lineLimit(3)
                        .truncationMode(.middle)

                    HStack(spacing: 10) {
                        Button("Choose folder") { model.chooseFolder() }
                            .buttonStyle(DeckButtonStyle(strong: true))
                        Button("Rescan") { model.startScan() }
                            .buttonStyle(DeckButtonStyle())
                            .disabled(model.rootPath == nil || model.isScanning)
                        if model.isScanning {
                            Button("Cancel scan") { model.cancelScan() }
                                .buttonStyle(DeckButtonStyle())
                        }
                    }

                    if let progress = model.progress, model.isScanning {
                        ScanBanner(progress: progress) { model.cancelScan() }
                            .padding(.top, 4)
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.panel)
                .overlay(Rectangle().strokeBorder(theme.rule, lineWidth: 1))

                statistics

                VStack(alignment: .leading, spacing: 8) {
                    Text("HOW INKCRATE TREATS YOUR FILES")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .tracking(1.4)
                        .foregroundStyle(theme.muted)
                    bullet("Files are read in place. Nothing is copied, moved, renamed, or deleted.")
                    bullet("Only audio files inside the chosen folder are read; symlinks that escape it are refused.")
                    bullet("No network APIs, analytics, crash uploads, or update checks are compiled in.")
                    bullet("The library database and artwork cache live in Application Support with owner-only permissions.")
                }
                .padding(.top, 6)

                Spacer(minLength: 10)
            }
            .padding(28)
        }
        .background(theme.background)
    }

    private var statistics: some View {
        HStack(spacing: 0) {
            stat(model.albums.count, "albums")
            divider
            stat(model.artistGroups.count, "artists")
            divider
            stat(model.playlists.count, "playlists")
            divider
            stat(model.albums.reduce(0) { $0 + $1.trackCount }, "tracks")
        }
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .background(theme.panel)
        .overlay(Rectangle().strokeBorder(theme.rule, lineWidth: 1))
    }

    private var divider: some View {
        Rectangle()
            .fill(theme.rule)
            .frame(width: 1, height: 30)
    }

    private func stat(_ value: Int, _ label: String) -> some View {
        VStack(spacing: 4) {
            Text("\(value)")
                .font(.system(size: 22, weight: .semibold, design: .monospaced))
                .foregroundStyle(theme.ink)
            Text(label.uppercased())
                .font(.system(size: 9, design: .monospaced))
                .tracking(1.2)
                .foregroundStyle(theme.muted)
        }
        .frame(maxWidth: .infinity)
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("—")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(theme.muted)
            Text(text)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
