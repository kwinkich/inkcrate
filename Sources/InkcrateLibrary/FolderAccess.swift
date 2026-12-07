import Foundation
import InkcrateCore

/// Security-scoped bookmarks keep the chosen folder available between launches
/// without asking the user again. The app is not sandboxed, but the bookmark is
/// still the only supported way to reopen a folder after a move.
public enum FolderAccess {
    public static func makeBookmark(for url: URL) throws -> Data {
        do {
            return try url.bookmarkData(
                options: [.withSecurityScope],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
        } catch {
            // Some volumes do not support security scope outside a sandbox.
            return try url.bookmarkData(
                options: [.minimalBookmark],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
        }
    }

    public static func resolve(_ data: Data) throws -> (url: URL, stale: Bool) {
        var stale = false
        do {
            let url = try URL(
                resolvingBookmarkData: data,
                options: [.withSecurityScope],
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            )
            return (url, stale)
        } catch {
            let url = try URL(
                resolvingBookmarkData: data,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            )
            return (url, stale)
        }
    }

    @discardableResult
    public static func startAccessing(_ url: URL) -> Bool {
        url.startAccessingSecurityScopedResource()
    }

    public static func stopAccessing(_ url: URL) {
        url.stopAccessingSecurityScopedResource()
    }
}
