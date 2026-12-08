import Foundation
import HapiClient
import UIKit

/// Per-chat scratchlist-attachment image loading (A-M4b), the
/// `GeneratedMediaLoader` pattern: `GET /scratchlist/attachments/:id` bytes
/// through the authed `APIClient` (URLCache underneath serves immutable
/// repeats — attachment content never changes for an id), plus a small
/// in-memory decode cache so list scrolling does not re-decode, with
/// single-flight per attachment id.
@MainActor
final class ScratchlistAttachmentLoader {
    private let api: APIClient
    private let sessionId: String
    private let cache = NSCache<NSString, UIImage>()
    private var inFlight: [String: Task<UIImage?, Never>] = [:]

    private static let maxDecodedImageDimension = 1600

    init(api: APIClient, sessionId: String) {
        self.api = api
        self.sessionId = sessionId
        cache.countLimit = 40
        cache.totalCostLimit = 32 * 1024 * 1024
    }

    func image(for attachmentId: String) async -> UIImage? {
        if let cached = cache.object(forKey: attachmentId as NSString) {
            return cached
        }
        if let running = inFlight[attachmentId] {
            return await running.value
        }
        let api = api
        let sessionId = sessionId
        let maxDimension = Self.maxDecodedImageDimension
        let task = Task<UIImage?, Never> {
            guard let payload = try? await api.scratchlistAttachment(
                sessionId: sessionId,
                attachmentId: attachmentId
            ) else {
                return nil
            }
            return await Task.detached(priority: .utility) {
                if let cgImage = AttachmentPreparer.decodeDownsampled(payload.data, maxDimension: maxDimension) {
                    return UIImage(cgImage: cgImage, scale: 1, orientation: .up)
                }
                return UIImage(data: payload.data)
            }.value
        }
        inFlight[attachmentId] = task
        let image = await task.value
        inFlight[attachmentId] = nil
        if let image {
            let cost = image.cgImage.map { $0.bytesPerRow * $0.height }
                ?? Int(image.size.width * image.size.height * image.scale * image.scale * 4)
            cache.setObject(image, forKey: attachmentId as NSString, cost: max(1, cost))
        }
        return image
    }
}
