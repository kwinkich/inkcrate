import InkcrateCore
import InkcratePlayback
import SwiftUI

struct SeekBar: View {
    let position: TimeInterval
    let duration: TimeInterval
    let onSeek: (TimeInterval) -> Void

    @Environment(\.inkcrateTheme) private var theme
    @State private var dragging = false
    @State private var dragFraction: Double = 0

    private var fraction: Double {
        guard duration > 0 else { return 0 }
        return min(max((dragging ? dragFraction : position / duration), 0), 1)
    }

    var body: some View {
        GeometryReader { geometry in
            let width = max(geometry.size.width, 1)
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(theme.rule)
                    .frame(height: 2)
                Rectangle()
                    .fill(theme.ink)
                    .frame(width: width * fraction, height: 2)
                Rectangle()
                    .fill(theme.ink)
                    .frame(width: 2, height: 10)
                    .offset(x: max(0, min(width - 2, width * fraction - 1)))
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        dragging = true
                        dragFraction = min(max(value.location.x / width, 0), 1)
                    }
                    .onEnded { _ in
                        dragging = false
                        onSeek(dragFraction * duration)
                    }
            )
        }
        .frame(height: 14)
        .accessibilityElement()
        .accessibilityLabel("Seek")
        .accessibilityValue(Format.duration(position))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onSeek(min(duration, position + 10))
            case .decrement: onSeek(max(0, position - 10))
            @unknown default: break
            }
        }
    }
}

struct TransportButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 12
    var active = false
    var action: () -> Void

    @Environment(\.inkcrateTheme) private var theme
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .frame(width: size + 14, height: size + 14)
                .foregroundStyle(active ? theme.background : theme.ink)
                .background(active ? theme.ink : hovering ? theme.raised : .clear)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Repeat and shuffle live together everywhere they appear.
struct QueueModes: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack(spacing: 2) {
            TransportButton(
                symbol: model.player.isShuffled ? "shuffle.circle.fill" : "shuffle",
                label: model.player.isShuffled ? "Shuffle on" : "Shuffle off",
                size: 11,
                active: model.player.isShuffled
            ) {
                model.player.setShuffled(!model.player.isShuffled)
            }
            TransportButton(
                symbol: repeatSymbol,
                label: model.player.repeatMode.title,
                size: 11,
                active: model.player.repeatMode != .off
            ) {
                model.player.cycleRepeatMode()
            }
        }
    }

    private var repeatSymbol: String {
        switch model.player.repeatMode {
        case .off: "repeat"
        case .all: "repeat.circle.fill"
        case .one: "repeat.1.circle.fill"
        }
    }
}

struct Transport: View {
    @EnvironmentObject private var model: AppModel
    var compact = false

    var body: some View {
        HStack(spacing: compact ? 2 : 6) {
            QueueModes()
            Spacer(minLength: 4)
            TransportButton(symbol: "backward.end.fill", label: "Previous", size: compact ? 11 : 13) {
                model.player.previous()
            }
            Button {
                model.player.togglePlayPause()
            } label: {
                Image(systemName: model.player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: compact ? 13 : 15, weight: .semibold))
                    .frame(width: compact ? 32 : 38, height: compact ? 28 : 32)
                    .foregroundStyle(themeBackground)
                    .background(themeInk)
            }
            .buttonStyle(.plain)
            .help(model.player.isPlaying ? "Pause" : "Play")
            .accessibilityLabel(model.player.isPlaying ? "Pause" : "Play")
            TransportButton(symbol: "forward.end.fill", label: "Next", size: compact ? 11 : 13) {
                model.player.next()
            }
            Spacer(minLength: 4)
            if !compact {
                volume
            }
        }
    }

    @Environment(\.inkcrateTheme) private var theme
    private var themeInk: Color { theme.ink }
    private var themeBackground: Color { theme.background }

    private var volume: some View {
        HStack(spacing: 6) {
            TransportButton(
                symbol: model.player.volume <= 0.001 ? "speaker.slash.fill" : "speaker.wave.2.fill",
                label: "Mute",
                size: 10
            ) {
                model.player.volume = model.player.volume <= 0.001 ? 0.8 : 0
            }
            Slider(value: Binding(
                get: { model.player.volume },
                set: { model.player.volume = $0 }
            ), in: 0...1)
                .controlSize(.mini)
                .frame(width: 74)
                .tint(theme.muted)
                .accessibilityLabel("Volume")
        }
    }
}
