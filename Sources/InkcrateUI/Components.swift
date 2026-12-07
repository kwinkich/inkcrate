import InkcrateLibrary
import SwiftUI

public struct DeckButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.inkcrateTheme) private var theme
    public var strong: Bool

    public init(strong: Bool = false) {
        self.strong = strong
    }

    public func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            Text("[").accessibilityHidden(true)
            configuration.label.layoutPriority(1)
            Text("]").accessibilityHidden(true)
        }
        .font(.system(size: 11, weight: .semibold, design: .monospaced))
        .tracking(0.6)
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .foregroundStyle(strong ? theme.background : theme.ink)
        .background(strong ? theme.ink : configuration.isPressed ? theme.rule : theme.panel)
        .overlay(
            Rectangle()
                .strokeBorder(strong ? theme.ink : theme.rule, lineWidth: 1)
        )
        .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.78 : 1)
        .contentShape(Rectangle())
    }
}

public struct Rule: View {
    @Environment(\.inkcrateTheme) private var theme

    public init() {}

    public var body: some View {
        Rectangle()
            .fill(theme.rule)
            .frame(height: 1)
    }
}

public struct SectionLabel: View {
    @Environment(\.inkcrateTheme) private var theme
    private let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .tracking(1.6)
            .foregroundStyle(theme.muted)
    }
}

public struct KeyHint: View {
    @Environment(\.inkcrateTheme) private var theme
    private let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundStyle(theme.muted)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .overlay(Rectangle().strokeBorder(theme.rule, lineWidth: 1))
    }
}

public struct EmptyState: View {
    @Environment(\.inkcrateTheme) private var theme
    public let seed: String
    public let title: String
    public let message: String
    public let actionTitle: String?
    public let action: (() -> Void)?

    public init(
        seed: String,
        title: String,
        message: String,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.seed = seed
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        VStack(spacing: 22) {
            ASCIIPlateView(seed: seed, columns: 26, rows: 15)
                .frame(width: 240, height: 150)
                .padding(12)
                .background(theme.coverBackground)
                .overlay(Rectangle().strokeBorder(theme.rule, lineWidth: 1))
                .accessibilityHidden(true)
            VStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold, design: .monospaced))
                    .foregroundStyle(theme.ink)
                Text(message)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(theme.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }
            if let actionTitle, let action {
                Button(actionTitle.uppercased(), action: action)
                    .buttonStyle(DeckButtonStyle(strong: true))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }
}

public struct ScanBanner: View {
    @Environment(\.inkcrateTheme) private var theme
    public let progress: ScanProgress
    public let onCancel: () -> Void

    public init(progress: ScanProgress, onCancel: @escaping () -> Void) {
        self.progress = progress
        self.onCancel = onCancel
    }

    public var body: some View {
        HStack(spacing: 14) {
            Text("SCANNING")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .tracking(1.4)
                .foregroundStyle(theme.accent)
            Text("\(progress.filesIndexed) indexed · \(progress.filesSeen) seen · \(progress.filesFailed) failed")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(theme.muted)
            Spacer()
            Text(progress.currentPath ?? progress.phase.rawValue)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(theme.muted)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 360, alignment: .trailing)
            Button("CANCEL", action: onCancel)
                .buttonStyle(DeckButtonStyle())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(theme.panel)
        .overlay(Rectangle().strokeBorder(theme.rule, lineWidth: 1))
    }
}
