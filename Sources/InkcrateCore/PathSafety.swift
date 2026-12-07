import Foundation

/// Path handling with one rule: nothing may escape the selected music folder.
///
/// The app is unsandboxed (see `docs/ARCHITECTURE.md`), so these checks are the
/// boundary between library metadata and arbitrary filesystem access.
public enum PathSafety {
    /// Resolves `.`/`..` and symlinks. Use sparingly: it touches the disk.
    public static func canonical(_ url: URL) -> URL {
        url.standardizedFileURL.resolvingSymlinksInPath()
    }

    /// True when `child` is `root` or lives underneath it. Comparison happens on
    /// canonical paths with an explicit separator, so `/Music2` is not inside
    /// `/Music`.
    public static func isContained(_ child: URL, in root: URL) -> Bool {
        let rootPath = canonical(root).path
        let childPath = canonical(child).path
        if childPath == rootPath { return true }
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        return childPath.hasPrefix(prefix)
    }

    /// Returns the relative path stored in the database, using `/` separators.
    public static func relativePath(of child: URL, in root: URL) throws -> String {
        guard isContained(child, in: root) else { throw InkcrateError.pathOutsideRoot }
        let rootPath = canonical(root).path
        let childPath = canonical(child).path
        guard childPath != rootPath else { throw InkcrateError.invalidPath }
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        guard childPath.hasPrefix(prefix) else { throw InkcrateError.pathOutsideRoot }
        let relative = String(childPath.dropFirst(prefix.count))
        try validate(relativePath: relative)
        return relative
    }

    /// Validates a path that came from the database or a playlist. This is a
    /// lexical check; callers that touch the file must also verify containment.
    public static func validate(relativePath: String) throws {
        guard !relativePath.isEmpty,
              !relativePath.hasPrefix("/"),
              !relativePath.contains("\\"),
              !relativePath.utf8.contains(0),
              relativePath.utf8.count <= Limits.maxRelativePathBytes else {
            throw relativePath.utf8.count > Limits.maxRelativePathBytes
                ? InkcrateError.pathTooLong
                : InkcrateError.invalidPath
        }
        let parts = relativePath.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count <= Limits.maxPathComponents else {
            throw InkcrateError.tooManyPathComponents
        }
        for part in parts {
            guard !part.isEmpty, part != ".", part != ".." else {
                throw InkcrateError.invalidPath
            }
        }
    }

    /// Builds an absolute URL from a validated relative path and confirms the
    /// final, symlink-resolved location is still inside `root`.
    public static func resolve(relativePath: String, in root: URL) throws -> URL {
        try validate(relativePath: relativePath)
        var url = canonical(root)
        for part in relativePath.split(separator: "/") {
            url.appendPathComponent(String(part), isDirectory: false)
        }
        guard isContained(url, in: root) else { throw InkcrateError.pathOutsideRoot }
        return url
    }

    /// The folder name is used as an album fallback, so it must be a single
    /// component and must never be empty.
    public static func singleComponent(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty,
              value != ".",
              value != "..",
              !value.contains("/"),
              !value.contains("\\"),
              !value.utf8.contains(0),
              value.utf8.count <= Limits.maxNameBytes else { return nil }
        return value
    }
}
