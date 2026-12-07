import Foundation

/// Deterministic ASCII artwork. The same album always gets the same plate, so
/// the shelf is stable across launches and machines.
public enum ASCIIArt {
    private static let palette = Array(" .:-=+*#%@")
    private static let blockPalette = Array(" ·:+#░▒▓█")

    /// A horizontally symmetric plate, `columns` × `rows` characters.
    public static func plate(seed: String, columns: Int = 24, rows: Int = 14) -> [String] {
        let columns = max(8, min(columns, 64))
        let rows = max(4, min(rows, 32))
        var generator = Generator(seed: seed)
        let half = (columns + 1) / 2
        var grid = [[Character]](repeating: [Character](repeating: " ", count: columns), count: rows)
        for row in 0..<rows {
            for column in 0..<half {
                let value = generator.next()
                // Bias towards sparse plates: empty space is part of the look.
                let character: Character
                switch value % 10 {
                case 0...3: character = " "
                case 4...6: character = blockPalette[Int(value % 4)]
                default: character = blockPalette[4 + Int(value % 5)]
                }
                grid[row][column] = character
                grid[row][columns - 1 - column] = character
            }
        }
        return grid.map { String($0) }
    }

    /// Up to two initials, uppercased. Used as a typographic fallback when the
    /// plate is too small to read.
    public static func initials(_ raw: String) -> String {
        let words = raw
            .split(whereSeparator: { $0.isWhitespace || $0 == "-" || $0 == "/" })
            .prefix(2)
        let letters = words.compactMap { $0.first.map(String.init) }.joined()
        let value = letters.uppercased()
        return value.isEmpty ? "?" : String(value.prefix(2))
    }

    /// FNV-1a, 64-bit. Not cryptographic; only used for stable visual noise.
    private struct Generator {
        private var state: UInt64

        init(seed: String) {
            var hash: UInt64 = 0xcbf29ce484222325
            for byte in seed.utf8 {
                hash ^= UInt64(byte)
                hash = hash &* 0x100000001b3
            }
            state = hash == 0 ? 0x9e3779b97f4a7c15 : hash
        }

        mutating func next() -> UInt64 {
            state ^= state >> 12
            state ^= state << 25
            state ^= state >> 27
            return state &* 2685821657736338717
        }
    }
}
