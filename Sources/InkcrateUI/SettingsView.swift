import InkcrateCore
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.inkcrateTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                SectionLabel("Settings")
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(DeckButtonStyle(strong: true))
                    .keyboardShortcut(.defaultAction)
            }
            Rule()

            settingGroup("Appearance") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        ForEach(ThemeName.allCases) { name in
                            Button {
                                model.themeName = name
                            } label: {
                                VStack(spacing: 6) {
                                    themeSwatch(name)
                                    Text(name.title.uppercased())
                                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                        .tracking(0.8)
                                        .foregroundStyle(model.themeName == name ? theme.ink : theme.muted)
                                }
                                .padding(8)
                                .background(model.themeName == name ? theme.raised : .clear)
                                .overlay(
                                    Rectangle().strokeBorder(
                                        model.themeName == name ? theme.ink : theme.rule,
                                        lineWidth: 1
                                    )
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(name.title) theme")
                            .accessibilityAddTraits(model.themeName == name ? .isSelected : [])
                        }
                    }
                }
            }

            settingGroup("Behaviour") {
                VStack(alignment: .leading, spacing: 12) {
                    Toggle(isOn: $model.quietMode) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Quiet mode")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(theme.ink)
                            Text("Disable hover animation and decorative motion.")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(theme.muted)
                        }
                    }
                    .toggleStyle(.switch)
                    .tint(theme.accent)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Volume")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(theme.ink)
                        HStack {
                            Slider(value: Binding(
                                get: { model.player.volume },
                                set: { model.player.volume = $0 }
                            ), in: 0...1)
                                .tint(theme.muted)
                            Text(String(format: "%d%%", Int((model.player.volume * 100).rounded())))
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(theme.muted)
                                .frame(width: 38, alignment: .trailing)
                        }
                    }
                }
            }

            settingGroup("Library") {
                VStack(alignment: .leading, spacing: 8) {
                    Text(model.rootPath ?? "No folder selected")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(theme.muted)
                        .lineLimit(2)
                        .truncationMode(.middle)
                    HStack(spacing: 8) {
                        Button("Choose folder") { model.chooseFolder() }
                            .buttonStyle(DeckButtonStyle())
                        Button("Rescan") { model.startScan() }
                            .buttonStyle(DeckButtonStyle())
                            .disabled(model.rootPath == nil || model.isScanning)
                    }
                }
            }

            settingGroup("About") {
                VStack(alignment: .leading, spacing: 6) {
                    infoRow("Version", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")
                    infoRow("License", "MIT")
                    infoRow("Network", "none — no analytics, no crash reporting, no automatic checks")
                    infoRow("Files", "read in place, never copied or modified")
                    Link("Project homepage", destination: URL(string: "https://github.com/kwinkich/inkcrate")!)
                    Link("Releases", destination: URL(string: "https://github.com/kwinkich/inkcrate/releases")!)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(theme.accent)
                        .padding(.top, 2)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(width: 540, height: 560, alignment: .top)
        .background(theme.background)
    }

    private func themeSwatch(_ name: ThemeName) -> some View {
        let swatch = InkcrateTheme.tokens(for: name, scheme: theme.isDark ? .dark : .light)
        return ZStack {
            swatch.background
            VStack(spacing: 2) {
                Rectangle().fill(swatch.ink).frame(height: 2)
                Rectangle().fill(swatch.rule).frame(height: 1)
                Rectangle().fill(swatch.muted).frame(width: 16, height: 1)
            }
            .padding(4)
        }
        .frame(width: 56, height: 34)
    }

    private func settingGroup<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .tracking(1.4)
                .foregroundStyle(theme.muted)
            content()
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label.uppercased())
                .font(.system(size: 9, design: .monospaced))
                .tracking(0.8)
                .foregroundStyle(theme.muted)
                .frame(width: 74, alignment: .leading)
            Text(value)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
