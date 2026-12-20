import Foundation
import HapiClient
import UIKit
import UniformTypeIdentifiers

/// Owns a private, non-user-selected path. References held by a player/share
/// sheet keep the file alive even after eviction from the per-chat cache.
final class GeneratedMediaFile: Sendable {
    let url: URL
    let byteCount: Int
    private let directory: URL

    init(data: Data, fileName: String, mimeType: String?) throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("hapi-media-\(UUID().uuidString)", isDirectory: true)
        // Neither the wire filename nor the media id may select a local path.
        var name = String((fileName.replacingOccurrences(of: "\\", with: "/")
            .components(separatedBy: "/").last ?? "").unicodeScalars
            .filter { !CharacterSet.controlCharacters.contains($0) })
        if name.isEmpty || name == "." || name == ".." { name = "media" }
        let suppliedExtension = (name as NSString).pathExtension
        let mime = mimeType?.split(separator: ";", maxSplits: 1).first.map(String.init)?.lowercased()
        let fallbackExtension = mime.flatMap { UTType(mimeType: $0)?.preferredFilenameExtension } ?? ""
        let ext = suppliedExtension.isEmpty || suppliedExtension.utf8.count > 32
            ? fallbackExtension : suppliedExtension
        var stem = (name as NSString).deletingPathExtension
        let suffix = ext.isEmpty ? "" : ".\(ext)"
        // APFS limits components by UTF-8 bytes, not Swift character count.
        while stem.utf8.count + suffix.utf8.count > 220 { stem.removeLast() }
        if stem.isEmpty { stem = "media" }
        name = stem + suffix
        url = directory.appendingPathComponent(name)
        byteCount = data.count
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }
}

/// Authenticated bytes (including JWT refresh) stay on APIClient, never on an
/// AVPlayer URL. Images decode off-main; other media is staged off-main to
/// private files for native playback/preview/sharing. Both paths single-flight.
@MainActor
final class GeneratedMediaLoader {
    typealias Fetch = @Sendable (String) async throws -> (data: Data, mimeType: String?)
    typealias ProgressFetch = @Sendable (String, @escaping @Sendable (HTTPDownloadProgress) -> Void) async throws -> (data: Data, mimeType: String?)
    private let fetch: ProgressFetch
    private let images = NSCache<NSString, UIImage>()
    private let files = NSCache<NSString, GeneratedMediaFile>()
    private var imageTasks: [String: Task<UIImage, Error>] = [:]
    private var fileTasks: [String: Task<GeneratedMediaFile, Error>] = [:]
    private var imageProgressListeners: [String: [UUID: @MainActor (HTTPDownloadProgress) -> Void]] = [:]
    private var fileProgressListeners: [String: [UUID: @MainActor (HTTPDownloadProgress) -> Void]] = [:]
    private var latestImageProgress: [String: HTTPDownloadProgress] = [:]
    private var latestFileProgress: [String: HTTPDownloadProgress] = [:]

    convenience init(api: APIClient, sessionId: String) {
        self.init(fetchWithProgress: { imageId, onProgress in
            try await api.generatedImage(sessionId: sessionId, imageId: imageId, onProgress: onProgress)
        })
    }

    /// Max decoded pixel dimension for cached generated images (crisp at 3x on
    /// inline 360 pt cards and zoomable viewer while avoiding 4K/12MP RAM spikes).
    private static let maxDecodedImageDimension = 1600

    convenience init(fetch: @escaping Fetch) {
        self.init(fetchWithProgress: { imageId, _ in
            try await fetch(imageId)
        })
    }

    init(fetchWithProgress: @escaping ProgressFetch) {
        self.fetch = fetchWithProgress
        images.countLimit = 24
        images.totalCostLimit = 48 * 1024 * 1024
        files.countLimit = 8
        files.totalCostLimit = 100 * 1024 * 1024
    }

    /// Synchronous memory-cache lookup so recycled image rows render at their
    /// full size immediately without flashing a placeholder spinner.
    func cachedImage(for imageId: String) -> UIImage? {
        images.object(forKey: imageId as NSString)
    }

    func image(
        for imageId: String,
        onProgress: (@MainActor (HTTPDownloadProgress) -> Void)? = nil
    ) async throws -> UIImage {
        if let cached = images.object(forKey: imageId as NSString) { return cached }
        let listenerId = onProgress.map { listener -> UUID in
            let id = UUID()
            imageProgressListeners[imageId, default: [:]][id] = listener
            if let latest = latestImageProgress[imageId] {
                listener(latest)
            }
            return id
        }
        defer {
            if let listenerId {
                imageProgressListeners[imageId]?[listenerId] = nil
                if imageProgressListeners[imageId]?.isEmpty == true {
                    imageProgressListeners[imageId] = nil
                }
            }
        }
        if let task = imageTasks[imageId] { return try await task.value }
        let fetch = fetch
        let maxDimension = Self.maxDecodedImageDimension
        let task = Task { [weak self] in
            let payload = try await fetch(imageId) { progress in
                Task { @MainActor [weak self] in
                    self?.publishImageProgress(progress, for: imageId)
                }
            }
            return try await Task.detached(priority: .utility) {
                let decoded: UIImage?
                if let cgImage = AttachmentPreparer.decodeDownsampled(payload.data, maxDimension: maxDimension) {
                    decoded = UIImage(cgImage: cgImage, scale: 1, orientation: .up).preparingForDisplay()
                        ?? UIImage(cgImage: cgImage, scale: 1, orientation: .up)
                } else {
                    decoded = UIImage(data: payload.data)?.preparingForDisplay()
                }
                guard let image = decoded else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                return image
            }.value
        }
        imageTasks[imageId] = task
        defer {
            imageTasks[imageId] = nil
            latestImageProgress[imageId] = nil
        }
        let image = try await task.value
        let cost = image.cgImage.map { $0.bytesPerRow * $0.height }
            ?? Int(image.size.width * image.size.height * image.scale * image.scale * 4)
        images.setObject(image, forKey: imageId as NSString, cost: max(1, cost))
        return image
    }

    func file(
        for imageId: String,
        fileName: String,
        mimeType: String?,
        onProgress: (@MainActor (HTTPDownloadProgress) -> Void)? = nil
    ) async throws -> GeneratedMediaFile {
        if let cached = files.object(forKey: imageId as NSString) { return cached }
        let listenerId = onProgress.map { listener -> UUID in
            let id = UUID()
            fileProgressListeners[imageId, default: [:]][id] = listener
            if let latest = latestFileProgress[imageId] {
                listener(latest)
            }
            return id
        }
        defer {
            if let listenerId {
                fileProgressListeners[imageId]?[listenerId] = nil
                if fileProgressListeners[imageId]?.isEmpty == true {
                    fileProgressListeners[imageId] = nil
                }
            }
        }
        if let task = fileTasks[imageId] { return try await task.value }
        let fetch = fetch
        let task = Task { [weak self] in
            let payload = try await fetch(imageId) { progress in
                Task { @MainActor [weak self] in
                    self?.publishFileProgress(progress, for: imageId)
                }
            }
            return try await Task.detached(priority: .utility) {
                try GeneratedMediaFile(data: payload.data, fileName: fileName,
                                       mimeType: mimeType ?? payload.mimeType)
            }.value
        }
        fileTasks[imageId] = task
        defer {
            fileTasks[imageId] = nil
            latestFileProgress[imageId] = nil
        }
        let file = try await task.value
        files.setObject(file, forKey: imageId as NSString, cost: file.byteCount)
        return file
    }

    private func publishImageProgress(_ progress: HTTPDownloadProgress, for imageId: String) {
        latestImageProgress[imageId] = progress
        guard let listeners = imageProgressListeners[imageId]?.values else { return }
        for listener in listeners {
            listener(progress)
        }
    }

    private func publishFileProgress(_ progress: HTTPDownloadProgress, for imageId: String) {
        latestFileProgress[imageId] = progress
        guard let listeners = fileProgressListeners[imageId]?.values else { return }
        for listener in listeners {
            listener(progress)
        }
    }
}
