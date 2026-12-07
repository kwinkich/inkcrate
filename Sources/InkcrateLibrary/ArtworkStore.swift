import CryptoKit
import Foundation
import ImageIO
import InkcrateCore
import UniformTypeIdentifiers

/// Two-level artwork cache: a downscaled JPEG on disk plus a small in-memory
/// cache. Embedded art is never served to SwiftUI at full resolution.
public actor ArtworkStore {
    private let directory: URL
    private let cache = NSCache<NSString, NSData>()

    public init(directory: URL) throws {
        self.directory = directory
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o700],
            ofItemAtPath: directory.path
        )
        cache.countLimit = 96
        cache.totalCostLimit = 24 * 1_024 * 1_024
    }

    public static func defaultDirectory() throws -> URL {
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return support
            .appendingPathComponent("Inkcrate", isDirectory: true)
            .appendingPathComponent("Artwork", isDirectory: true)
    }

    /// Validates, downscales and stores an image. Returns a content hash, not a
    /// path, so the database never contains filesystem paths for artwork.
    public func store(_ data: Data) throws -> String? {
        guard !data.isEmpty else { return nil }
        guard data.count <= Limits.maxArtworkBytes else { throw InkcrateError.artworkTooLarge }

        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let file = directory.appendingPathComponent(hash + ".jpg", isDirectory: false)
        if FileManager.default.fileExists(atPath: file.path) { return hash }

        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0 else {
            throw InkcrateError.invalidImage
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Limits.maxArtworkDimension,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw InkcrateError.invalidImage
        }

        let encoded = NSMutableData()
        guard let writer = CGImageDestinationCreateWithData(
            encoded,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            throw InkcrateError.invalidImage
        }
        CGImageDestinationAddImage(
            writer,
            image,
            [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary
        )
        guard CGImageDestinationFinalize(writer) else { throw InkcrateError.invalidImage }

        try (encoded as Data).write(to: file, options: [.atomic])
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o600],
            ofItemAtPath: file.path
        )
        return hash
    }

    /// Returns JPEG data for a hash. The hash is validated as hex, so a damaged
    /// database cannot turn this into path traversal.
    public func data(for hash: String) -> Data? {
        guard Self.isValidHash(hash) else { return nil }
        let key = hash as NSString
        if let cached = cache.object(forKey: key) { return cached as Data }
        let file = directory.appendingPathComponent(hash + ".jpg", isDirectory: false)
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return nil }
        cache.setObject(data as NSData, forKey: key, cost: data.count)
        return data
    }

    public func remove(hash: String) {
        guard Self.isValidHash(hash) else { return }
        cache.removeObject(forKey: hash as NSString)
        let file = directory.appendingPathComponent(hash + ".jpg", isDirectory: false)
        try? FileManager.default.removeItem(at: file)
    }

    private static func isValidHash(_ hash: String) -> Bool {
        hash.count == 64 && hash.allSatisfy { character in
            character.isNumber || ("a"..."f").contains(character)
        }
    }
}
