import Foundation
import InkcrateCore

public struct AudioFileCandidate: Sendable, Equatable {
    public let url: URL
    public let relativePath: String
    public let size: Int64
    public let mtime: Double

    public init(url: URL, relativePath: String, size: Int64, mtime: Double) {
        self.url = url
        self.relativePath = relativePath
        self.size = size
        self.mtime = mtime
    }
}

public struct WalkResult: Sendable, Equatable {
    public var files: [AudioFileCandidate]
    public var failedDirectories: Int
    public var skipped: Int

    public init(files: [AudioFileCandidate], failedDirectories: Int, skipped: Int) {
        self.files = files
        self.failedDirectories = failedDirectories
        self.skipped = skipped
    }
}

/// Recursive audio file walker with three safety rules:
///
/// 1. A symlink is followed only when its target is still inside the library
///    root. A link to `/` cannot turn a scan into a disk-wide read.
/// 2. Every canonical directory is visited at most once, so symlink cycles end.
/// 3. Depth is bounded by `Limits.maxScanDepth`.
public enum FileWalker {
    public static func walk(root: URL) throws -> WalkResult {
        let canonicalRoot = PathSafety.canonical(root)
        let rootValues = try? canonicalRoot.resourceValues(forKeys: [.isDirectoryKey])
        guard rootValues?.isDirectory == true else {
            throw InkcrateError.folderUnavailable
        }
        _ = try FileManager.default.contentsOfDirectory(atPath: canonicalRoot.path)

        var result = WalkResult(files: [], failedDirectories: 0, skipped: 0)
        var visited: Set<String> = []
        try visit(
            directory: canonicalRoot,
            root: canonicalRoot,
            depth: 0,
            visited: &visited,
            result: &result
        )
        result.files.sort { $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending }
        return result
    }

    private static func visit(
        directory: URL,
        root: URL,
        depth: Int,
        visited: inout Set<String>,
        result: inout WalkResult
    ) throws {
        try Task.checkCancellation()
        guard depth <= Limits.maxScanDepth else {
            result.skipped += 1
            return
        }
        let canonical = PathSafety.canonical(directory)
        guard PathSafety.isContained(canonical, in: root) else {
            result.skipped += 1
            return
        }
        guard visited.insert(canonical.path).inserted else { return }

        let keys: Set<URLResourceKey> = [
            .isDirectoryKey,
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .isPackageKey,
            .fileSizeKey,
            .contentModificationDateKey,
            .nameKey,
        ]

        let entries: [URL]
        do {
            entries = try FileManager.default.contentsOfDirectory(
                at: canonical,
                includingPropertiesForKeys: Array(keys),
                options: [.skipsHiddenFiles]
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            result.failedDirectories += 1
            return
        }

        for entry in entries {
            try Task.checkCancellation()
            guard let values = try? entry.resourceValues(forKeys: keys) else {
                result.skipped += 1
                continue
            }

            var target = entry
            if values.isSymbolicLink == true {
                let resolved = PathSafety.canonical(entry)
                guard PathSafety.isContained(resolved, in: root) else {
                    // Never follow a link that leaves the selected folder.
                    result.skipped += 1
                    continue
                }
                target = resolved
            }

            if values.isDirectory == true || values.isPackage == true {
                if values.isPackage == true {
                    result.skipped += 1
                    continue
                }
                try visit(
                    directory: target,
                    root: root,
                    depth: depth + 1,
                    visited: &visited,
                    result: &result
                )
                continue
            }

            guard values.isRegularFile == true else { continue }
            guard AudioFormat(url: entry) != nil else {
                result.skipped += 1
                continue
            }
            guard let size = values.fileSize, size > 0 else {
                result.skipped += 1
                continue
            }
            guard Int64(size) <= Limits.maxAudioFileBytes else {
                result.skipped += 1
                continue
            }

            let relative: String
            do {
                relative = try PathSafety.relativePath(of: target, in: root)
            } catch {
                result.skipped += 1
                continue
            }
            let mtime = values.contentModificationDate?.timeIntervalSince1970 ?? 0
            result.files.append(
                AudioFileCandidate(
                    url: target,
                    relativePath: relative,
                    size: Int64(size),
                    mtime: mtime
                )
            )
        }
    }
}
