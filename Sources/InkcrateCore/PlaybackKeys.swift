import Foundation

/// Layout-independent keyboard actions.
///
/// Matching happens on physical macOS virtual key codes, not characters, so
/// Space, F, K and the arrows behave identically in English and Russian
/// layouts. `NSEvent` translation lives in the app layer; this type is pure and
/// fully testable.
public struct KeyModifiers: OptionSet, Sendable, Equatable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }

    public static let command = KeyModifiers(rawValue: 1 << 0)
    public static let option = KeyModifiers(rawValue: 1 << 1)
    public static let shift = KeyModifiers(rawValue: 1 << 2)
    public static let control = KeyModifiers(rawValue: 1 << 3)
}

public enum PlaybackAction: Equatable, Sendable {
    case playPause
    case nextTrack
    case previousTrack
    case seekBackward(seconds: Int)
    case seekForward(seconds: Int)
    case volumeUp
    case volumeDown
    case toggleMute
    case openPalette
    case openSearch
    case goLibrary
    case goPlaylists
    case toggleNowPlaying
    case toggleQuietMode
    case openSettings
}

public enum PlaybackKeys {
    public enum KeyCode {
        public static let f: UInt16 = 3
        public static let p: UInt16 = 35
        public static let l: UInt16 = 37
        public static let k: UInt16 = 40
        public static let comma: UInt16 = 43
        public static let n: UInt16 = 45
        public static let space: UInt16 = 49
        public static let escape: UInt16 = 53
        public static let leftArrow: UInt16 = 123
        public static let rightArrow: UInt16 = 124
        public static let downArrow: UInt16 = 125
        public static let upArrow: UInt16 = 126
    }

    /// Returns the action for a key press, or `nil` when the event should be
    /// handled by the text system. Command shortcuts stay active while editing;
    /// bare Space/arrows do not steal keystrokes from a text field.
    public static func action(
        keyCode: UInt16,
        modifiers: KeyModifiers,
        isTextEditing: Bool
    ) -> PlaybackAction? {
        let command = modifiers.contains(.command)
        let option = modifiers.contains(.option)
        let shift = modifiers.contains(.shift)
        let control = modifiers.contains(.control)

        if command, !option, !control {
            switch (keyCode, shift) {
            case (KeyCode.k, false): return .openPalette
            case (KeyCode.f, false): return .openSearch
            case (KeyCode.l, false): return .goLibrary
            case (KeyCode.p, false): return .goPlaylists
            case (KeyCode.n, true): return .toggleNowPlaying
            case (KeyCode.comma, false): return .openSettings
            case (KeyCode.leftArrow, false): return .previousTrack
            case (KeyCode.rightArrow, false): return .nextTrack
            default: break
            }
        }

        guard !isTextEditing, !command, !option, !control else { return nil }

        switch keyCode {
        case KeyCode.space: return .playPause
        case KeyCode.leftArrow: return .seekBackward(seconds: 5)
        case KeyCode.rightArrow: return .seekForward(seconds: 5)
        case KeyCode.upArrow: return .volumeUp
        case KeyCode.downArrow: return .volumeDown
        case KeyCode.f where !shift: return .toggleQuietMode
        default: return nil
        }
    }
}
