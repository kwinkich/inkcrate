import Foundation

/// Turns arbitrary user input into a safe FTS5 MATCH expression.
///
/// Every token is double-quoted and prefix-matched, so FTS operators (`OR`,
/// `NOT`, `NEAR`, `*`, `-`, `:`) are searched for literally instead of being
/// interpreted. Quotes are doubled, and the token count is capped to keep the
/// query bounded.
public enum FTSQuery {
    public static func sanitize(_ raw: String) -> String? {
        guard raw.utf8.count <= Limits.maxSearchBytes else {
            return sanitize(String(decoding: raw.utf8.prefix(Limits.maxSearchBytes), as: UTF8.self))
        }
        let tokens = raw
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .prefix(8)
        guard !tokens.isEmpty else { return nil }
        return tokens
            .map { token in
                let escaped = token.replacingOccurrences(of: "\"", with: "\"\"")
                return "\"\(escaped)\"*"
            }
            .joined(separator: " ")
    }
}
