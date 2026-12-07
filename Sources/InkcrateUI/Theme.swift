import SwiftUI

public enum ThemeName: String, CaseIterable, Identifiable, Sendable {
    case paper
    case ink
    case system

    public static let storageKey = "appearance.theme"

    public var id: Self { self }

    public var title: String {
        switch self {
        case .paper: "Paper"
        case .ink: "Ink"
        case .system: "System"
        }
    }

    public func resolved(for scheme: ColorScheme) -> ThemeName {
        switch self {
        case .system: scheme == .dark ? .ink : .paper
        case .paper, .ink: self
        }
    }
}

/// One set of design tokens, resolved from a theme name and the system color
/// scheme. Views never hard-code a color.
public struct InkcrateTheme: Sendable {
    public let name: ThemeName
    public let background: Color
    public let panel: Color
    public let raised: Color
    public let ink: Color
    public let muted: Color
    public let rule: Color
    public let accent: Color
    public let coverBackground: Color
    public let coverInk: Color
    public let isDark: Bool

    public static func tokens(for name: ThemeName, scheme: ColorScheme) -> InkcrateTheme {
        switch name.resolved(for: scheme) {
        case .ink:
            return InkcrateTheme(
                name: .ink,
                background: Color(red: 0.043, green: 0.043, blue: 0.043),
                panel: Color(red: 0.075, green: 0.075, blue: 0.075),
                raised: Color(red: 0.105, green: 0.105, blue: 0.105),
                ink: Color(red: 0.949, green: 0.941, blue: 0.918),
                muted: Color(red: 0.616, green: 0.604, blue: 0.573),
                rule: Color(red: 0.196, green: 0.192, blue: 0.184),
                accent: Color(red: 0.878, green: 0.337, blue: 0.247),
                coverBackground: Color(red: 0.086, green: 0.086, blue: 0.082),
                coverInk: Color(red: 0.949, green: 0.941, blue: 0.918),
                isDark: true
            )
        case .paper:
            return InkcrateTheme(
                name: .paper,
                background: Color(red: 0.953, green: 0.941, blue: 0.910),
                panel: Color(red: 0.918, green: 0.902, blue: 0.863),
                raised: Color(red: 0.980, green: 0.973, blue: 0.953),
                ink: Color(red: 0.082, green: 0.078, blue: 0.071),
                muted: Color(red: 0.408, green: 0.392, blue: 0.357),
                rule: Color(red: 0.780, green: 0.761, blue: 0.718),
                accent: Color(red: 0.698, green: 0.180, blue: 0.122),
                coverBackground: Color(red: 0.902, green: 0.886, blue: 0.847),
                coverInk: Color(red: 0.082, green: 0.078, blue: 0.071),
                isDark: false
            )
        case .system:
            return tokens(for: scheme == .dark ? .ink : .paper, scheme: scheme)
        }
    }

    /// A fixed paper palette for the mini panel preview and docs.
    public static let paper = tokens(for: .paper, scheme: .light)
    public static let ink = tokens(for: .ink, scheme: .dark)
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = InkcrateTheme.paper
}

private struct QuietModeKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    var inkcrateTheme: InkcrateTheme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }

    var inkcrateQuietMode: Bool {
        get { self[QuietModeKey.self] }
        set { self[QuietModeKey.self] = newValue }
    }
}
