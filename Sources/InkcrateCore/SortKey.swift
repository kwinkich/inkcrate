import Foundation

/// Sort keys are diacritic-insensitive and ignore leading English articles.
/// Music metadata is multilingual; the transformation is deterministic and
/// locale-independent so the same library sorts the same on every Mac.
public enum SortKey {
    private static let articles = ["the ", "a ", "an "]

    public static func make(_ raw: String) -> String {
        let folded = raw.folding(
            options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive],
            locale: Locale(identifier: "en_US_POSIX")
        )
        var value = folded
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        // `diacriticInsensitive` does not expand every Latin ligature.
        for (source, replacement) in [
            ("æ", "ae"), ("œ", "oe"), ("ø", "o"), ("ß", "ss"),
            ("ł", "l"), ("đ", "d"), ("ð", "d"), ("þ", "th"),
        ] {
            value = value.replacingOccurrences(of: source, with: replacement)
        }

        for article in articles where value.hasPrefix(article) {
            value = String(value.dropFirst(article.count))
            break
        }
        return value.isEmpty ? folded.lowercased() : value
    }

    public static func display(_ raw: String) -> String {
        raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
