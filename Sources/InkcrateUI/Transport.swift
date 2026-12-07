import InkcrateCore
import InkcratePlayback
import SwiftUI

/// Subscribes a subtree to `PlayerModel` without making the shelf rebuild
/// every time the playhead moves.
struct ObservingPlayer<Content: View>: View {
    @ObservedObject var player: PlayerModel
    @ViewBuilder var content: () -> Content

    var body: some View { content() }
}

struct SeekBar: View {
    @ObservedObject var player: PlayerModel
    let onSeek: (TimeInterval) -> Void

    @Environment(\.inkcrateTheme) private var theme
    @State private var dragging = false
    @State private var dragFraction: Double = 0

    var body: some View {
        GeometryReader { geometry in
            let width = max(geometry.size.width, 1)
            // The timeline redraws only this bar. Publishing the position
            // through the app model would rebuild the shelf on every frame.
            // The gesture stays outside the timeline so a frame tick cannot
            // cancel a drag.
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !player.isPlaying && !dragging)) { _ in
                let position = displayedPosition
                let fraction = player.duration > 0 ? min(max(position / player.duration, 0), 1) : 0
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
                .accessibilityElement()
                .accessibilityLabel("Seek")
                .accessibilityValue(Format.duration(position))
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        dragging = true
                        dragFraction = min(max(value.location.x / width, 0), 1)
                    }
                    .onEnded { _ in
                        dragging = false
                        onSeek(dragFraction * player.duration)
                    }
            )
        }
        .frame(height: 14)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onSeek(min(player.duration, player.livePosition + 10))
            case .decrement: onSeek(max(0, player.livePosition - 10))
            @unknown default: break
            }
        }
    }

    private var displayedPosition: TimeInterval {
        dragging ? dragFraction * player.duration : player.livePosition
    }
}

/// Redraws the elapsed time from the engine clock without publishing a new
/// position into the rest of the window.
struct ElapsedTime: View {
    @ObservedObject var player: PlayerModel

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !player.isPlaying)) { _ in
            Text(Format.duration(player.livePosition))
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
        VolumeSlider(player: model.player)
    }
}

/// The knob is bound to local state, so it tracks the pointer. The engine is
/// updated on each change; the published volume is committed when the drag
/// ends, which keeps the rest of the window from rebuilding mid-gesture.
struct VolumeSlider: View {
    @ObservedObject var player: PlayerModel
    var showsPercent = false

    @Environment(\.inkcrateTheme) private var theme
    @State private var value: Double = 0.8
    @State private var editing = false

    var body: some View {
        HStack(spacing: 6) {
            if !showsPercent {
                TransportButton(
                    symbol: value <= 0.001 ? "speaker.slash.fill" : "speaker.wave.2.fill",
                    label: "Mute",
                    size: 10
                ) {
                    let next = value <= 0.001 ? 0.8 : 0
                    value = next
                    player.volume = next
                }
            }
            Slider(value: $value, in: 0...1) { editing in
                self.editing = editing
                if editing {
                    player.previewVolume(value)
                } else {
                    player.volume = value
                }
            }
            .controlSize(showsPercent ? .small : .mini)
            .frame(width: showsPercent ? nil : 74)
            .tint(theme.muted)
            .accessibilityLabel("Volume")
            .onChange(of: value) { _, newValue in
                player.previewVolume(newValue)
            }
            if showsPercent {
                Text(String(format: "%d%%", Int((value * 100).rounded())))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(theme.muted)
                    .frame(width: 38, alignment: .trailing)
            }
        }
        .onAppear { value = player.volume }
        .onChange(of: player.volume) { _, published in
            if !editing, abs(published - value) > 0.001 {
                value = published
            }
        }
    }
}
