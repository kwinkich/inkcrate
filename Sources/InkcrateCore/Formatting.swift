import Foundation

/// Small, locale-independent formatters. Dates and numbers use the system
/// locale; durations and file sizes are intentionally fixed so the shelf looks
/// the same everywhere.
public enum Format {
    public static func duration(_ seconds: TimeInterval?) -> String {
        guard let seconds, seconds.isFinite, seconds >= 0 else { return "—" }
        let total = Int(seconds.rounded())
        let hours = total / 3_600
        let minutes = (total % 3_600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    public static func totalDuration(_ seconds: TimeInterval?) -> String {
        guard let seconds, seconds.isFinite, seconds > 0 else { return "—" }
        let total = Int(seconds.rounded())
        let hours = total / 3_600
        let minutes = (total % 3_600) / 60
        if hours > 0 { return "\(hours) hr \(minutes) min" }
        if minutes > 0 { return "\(minutes) min" }
        return "\(total) sec"
    }

    public static func fileSize(_ bytes: Int64) -> String {
        guard bytes >= 0 else { return "—" }
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = Double(bytes)
        var index = 0
        while value >= 1_024, index < units.count - 1 {
            value /= 1_024
            index += 1
        }
        if index == 0 { return "\(bytes) B" }
        return String(format: value >= 100 ? "%.0f %@" : "%.1f %@", value, units[index])
    }

    public static func trackNumber(disc: Int?, track: Int?) -> String {
        guard let track else { return "—" }
        if let disc, disc > 1 {
            return String(format: "%d.%02d", disc, track)
        }
        return String(format: "%02d", track)
    }

    /// A play counts once the listener has heard at least half the track.
    public static func countsAsPlay(position: TimeInterval, duration: TimeInterval) -> Bool {
        duration > 0 && position >= duration * 0.5
    }

    public static func year(_ value: Int?) -> String {
        guard let value, (1_000...9_999).contains(value) else { return "—" }
        return String(value)
    }

    public static func count(_ value: Int, singular: String, plural: String) -> String {
        "\(value) \(value == 1 ? singular : plural)"
    }
}
