import Foundation
import Observation
import UIKit
import UniformTypeIdentifiers
#if !targetEnvironment(macCatalyst)
import Photos
#endif

/// A recently created screenshot or photo candidate surfaced above the composer
/// for one-tap attachment (WeChat-style quick-attach).
struct RecentPhotoSuggestion: Equatable, Sendable {
    let assetId: String
    let createdAt: Date
    let isScreenshot: Bool
    let thumbnailData: Data
}

/// Full-resolution image payload loaded only when the user taps the suggestion.
struct RecentPhotoLoadedData: Sendable {
    let data: Data
    let filename: String
    let mimeType: String
}

enum RecentPhotoAuthorization: Equatable, Sendable {
    case authorized
    case limited
    case notDetermined
    case denied

    var canRead: Bool {
        self == .authorized || self == .limited
    }
}

/// Abstraction over PhotoKit so suggestion lifecycle, deduplication, and
/// auto-dismissal are unit-testable without triggering system permission prompts.
protocol RecentPhotoProviding: Sendable {
    func authorizationStatus() -> RecentPhotoAuthorization
    func requestAuthorizationIfNeeded() async -> RecentPhotoAuthorization
    func fetchLatestPhoto(since cutoff: Date) async -> RecentPhotoSuggestion?
    func loadFullImage(assetId: String) async -> RecentPhotoLoadedData?
    /// Registers for live Photo Library insertions while a chat is foregrounded.
    /// Returns a cancellation closure that unregisters the observer.
    func observeLibraryChanges(onChange: @escaping @Sendable () -> Void) -> @Sendable () -> Void
}

/// Tracks asset IDs already handled (attached, manually dismissed, auto-expired,
/// or manually picked) during this launch so the same photo never re-pops when
/// switching chats or foregrounding the app.
@MainActor
final class RecentPhotoSuggestionHistory {
    static let shared = RecentPhotoSuggestionHistory()

    private let maxEntries: Int
    private var order: [String] = []
    private var ids: Set<String> = []

    init(maxEntries: Int = 64) {
        self.maxEntries = max(1, maxEntries)
    }

    func contains(_ assetId: String) -> Bool {
        ids.contains(assetId)
    }

    func markConsumed(_ assetId: String) {
        guard !assetId.isEmpty else { return }
        if ids.insert(assetId).inserted {
            order.append(assetId)
            while order.count > maxEntries {
                let evicted = order.removeFirst()
                ids.remove(evicted)
            }
        }
    }
}

/// Coordinates checking for recent screenshots/photos, live PhotoKit updates,
/// deduplication, and timed auto-dismissal for one chat screen.
@MainActor @Observable
final class RecentPhotoSuggestionController {
    private(set) var suggestion: RecentPhotoSuggestion?
    private(set) var isAttaching = false

    private let provider: any RecentPhotoProviding
    private let history: RecentPhotoSuggestionHistory
    private let now: () -> Date
    private let recencyWindow: TimeInterval
    private let autoDismissDuration: Duration
    private let screenshotRetryDelay: Duration
    private let allowsPermissionPrompt: Bool

    private var isActive = false
    private var stopLibraryObservation: (@Sendable () -> Void)?
    private var activationTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    private var screenshotRetryTask: Task<Void, Never>?
    private var autoDismissTask: Task<Void, Never>?

    init(
        provider: any RecentPhotoProviding = PhotoKitRecentPhotoProvider.shared,
        history: RecentPhotoSuggestionHistory? = nil,
        now: @escaping () -> Date = Date.init,
        recencyWindow: TimeInterval = 120,
        autoDismissDuration: Duration = .seconds(12),
        screenshotRetryDelay: Duration = .milliseconds(1500),
        allowsPermissionPrompt: Bool = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
    ) {
        self.provider = provider
        self.history = history ?? .shared
        self.now = now
        self.recencyWindow = recencyWindow
        self.autoDismissDuration = autoDismissDuration
        self.screenshotRetryDelay = screenshotRetryDelay
        self.allowsPermissionPrompt = allowsPermissionPrompt
    }

    /// Called when the chat view appears or returns to the foreground.
    func activate() {
        isActive = true
        activationTask?.cancel()
        activationTask = Task { [weak self] in
            guard let self else { return }
            let status = self.provider.authorizationStatus()
            let effectiveStatus: RecentPhotoAuthorization
            if status.canRead {
                effectiveStatus = status
            } else if status == .notDetermined, self.allowsPermissionPrompt {
                effectiveStatus = await self.provider.requestAuthorizationIfNeeded()
            } else {
                return
            }
            guard !Task.isCancelled, self.isActive, effectiveStatus.canRead else { return }
            self.startObservingLibraryIfNeeded()
            await self.refreshNow()
        }
    }

    /// Called when the chat disappears or moves out of the foreground.
    func deactivate() {
        isActive = false
        activationTask?.cancel()
        activationTask = nil
        refreshTask?.cancel()
        refreshTask = nil
        screenshotRetryTask?.cancel()
        screenshotRetryTask = nil
        autoDismissTask?.cancel()
        autoDismissTask = nil
        stopLibraryObservation?()
        stopLibraryObservation = nil
        if !isAttaching {
            suggestion = nil
        }
    }

    /// Called when iOS notifies that the user took a screenshot while in HAPI.
    /// iOS writes screenshots to Photos asynchronously (often after the corner
    /// thumbnail preview dismisses), so we ensure observation is live and run a
    /// delayed fallback check.
    func handleScreenshotTaken() {
        guard isActive else { return }
        activate()
        screenshotRetryTask?.cancel()
        screenshotRetryTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: self.screenshotRetryDelay)
            guard !Task.isCancelled, self.isActive else { return }
            await self.refreshNow()
        }
    }

    /// Manually dismisses the current suggestion and prevents it from reappearing.
    func dismiss() {
        autoDismissTask?.cancel()
        autoDismissTask = nil
        if let current = suggestion {
            history.markConsumed(current.assetId)
        }
        suggestion = nil
    }

    /// Loads the full image bytes for the suggested asset and hands them to the
    /// caller's attachment pipeline without auto-sending.
    func attach(
        using handler: @escaping (RecentPhotoLoadedData) async -> Void,
        onFailure: @escaping () -> Void
    ) {
        guard let current = suggestion, !isAttaching else { return }
        autoDismissTask?.cancel()
        autoDismissTask = nil
        isAttaching = true
        history.markConsumed(current.assetId)

        Task { [weak self] in
            guard let self else { return }
            let loaded = await self.provider.loadFullImage(assetId: current.assetId)
            self.isAttaching = false
            if self.suggestion?.assetId == current.assetId {
                self.suggestion = nil
            }
            if let loaded {
                await handler(loaded)
            } else {
                onFailure()
            }
        }
    }

    // MARK: - Refresh & Observation

    private func startObservingLibraryIfNeeded() {
        guard stopLibraryObservation == nil else { return }
        stopLibraryObservation = provider.observeLibraryChanges { [weak self] in
            Task { @MainActor [weak self] in
                self?.scheduleDebouncedRefresh()
            }
        }
    }

    private func scheduleDebouncedRefresh() {
        guard isActive else { return }
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, let self, self.isActive else { return }
            await self.refreshNow()
        }
    }

    func refreshNow() async {
        guard isActive, !isAttaching, provider.authorizationStatus().canRead else { return }
        let currentNow = now()
        let cutoff = currentNow.addingTimeInterval(-recencyWindow)
        guard let latest = await provider.fetchLatestPhoto(since: cutoff) else { return }
        guard isActive, !isAttaching else { return }
        guard latest.createdAt >= cutoff,
              latest.createdAt <= currentNow.addingTimeInterval(5),
              !history.contains(latest.assetId) else {
            return
        }
        if suggestion?.assetId == latest.assetId {
            return
        }
        suggestion = latest
        scheduleAutoDismiss(for: latest.assetId)
    }

    private func scheduleAutoDismiss(for assetId: String) {
        autoDismissTask?.cancel()
        let duration = autoDismissDuration
        autoDismissTask = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled, let self else { return }
            guard self.suggestion?.assetId == assetId, !self.isAttaching else { return }
            self.history.markConsumed(assetId)
            self.suggestion = nil
        }
    }
}

// MARK: - PhotoKit implementation

final class PhotoKitRecentPhotoProvider: RecentPhotoProviding, @unchecked Sendable {
    static let shared = PhotoKitRecentPhotoProvider()

    private init() {}

    func authorizationStatus() -> RecentPhotoAuthorization {
        #if targetEnvironment(macCatalyst)
        return .denied
        #else
        return Self.mapStatus(PHPhotoLibrary.authorizationStatus(for: .readWrite))
        #endif
    }

    func requestAuthorizationIfNeeded() async -> RecentPhotoAuthorization {
        #if targetEnvironment(macCatalyst)
        return .denied
        #else
        let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if current != .notDetermined {
            return Self.mapStatus(current)
        }
        let updated = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return Self.mapStatus(updated)
        #endif
    }

    func fetchLatestPhoto(since cutoff: Date) async -> RecentPhotoSuggestion? {
        #if targetEnvironment(macCatalyst)
        return nil
        #else
        guard authorizationStatus().canRead else { return nil }
        return await Task.detached(priority: .userInitiated) {
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            options.predicate = NSPredicate(
                format: "mediaType == %d AND creationDate >= %@",
                PHAssetMediaType.image.rawValue,
                cutoff as NSDate
            )
            options.fetchLimit = 1
            guard let asset = PHAsset.fetchAssets(with: options).firstObject else {
                return nil
            }
            guard let thumbnailData = await Self.requestThumbnailData(for: asset) else {
                return nil
            }
            return RecentPhotoSuggestion(
                assetId: asset.localIdentifier,
                createdAt: asset.creationDate ?? Date(),
                isScreenshot: asset.mediaSubtypes.contains(.photoScreenshot),
                thumbnailData: thumbnailData
            )
        }.value
        #endif
    }

    func loadFullImage(assetId: String) async -> RecentPhotoLoadedData? {
        #if targetEnvironment(macCatalyst)
        return nil
        #else
        guard authorizationStatus().canRead else { return nil }
        return await Task.detached(priority: .userInitiated) {
            let assets = PHAsset.fetchAssets(withLocalIdentifiers: [assetId], options: nil)
            guard let asset = assets.firstObject else { return nil }
            let isScreenshot = asset.mediaSubtypes.contains(.photoScreenshot)
            return await Self.requestFullImageData(for: asset, isScreenshot: isScreenshot)
        }.value
        #endif
    }

    func observeLibraryChanges(onChange: @escaping @Sendable () -> Void) -> @Sendable () -> Void {
        #if targetEnvironment(macCatalyst)
        return {}
        #else
        guard authorizationStatus().canRead else { return {} }
        let observer = PhotoLibraryChangeBox(onChange: onChange)
        PHPhotoLibrary.shared().register(observer)
        return {
            PHPhotoLibrary.shared().unregisterChangeObserver(observer)
        }
        #endif
    }

    #if !targetEnvironment(macCatalyst)
    private static func mapStatus(_ status: PHAuthorizationStatus) -> RecentPhotoAuthorization {
        switch status {
        case .authorized:
            return .authorized
        case .limited:
            return .limited
        case .notDetermined:
            return .notDetermined
        case .denied, .restricted:
            return .denied
        @unknown default:
            return .denied
        }
    }

    private static func requestThumbnailData(for asset: PHAsset) async -> Data? {
        await withCheckedContinuation { continuation in
            let gate = OnceContinuation(continuation)
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.resizeMode = .fast
            options.isNetworkAccessAllowed = false
            options.isSynchronous = false
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: CGSize(width: 240, height: 280),
                contentMode: .aspectFill,
                options: options
            ) { image, _ in
                let jpeg = image?.jpegData(compressionQuality: 0.82)
                gate.resume(returning: jpeg)
            }
        }
    }

    private static func requestFullImageData(for asset: PHAsset, isScreenshot: Bool) async -> RecentPhotoLoadedData? {
        await withCheckedContinuation { continuation in
            let gate = OnceContinuation(continuation)
            let options = PHImageRequestOptions()
            options.version = .current
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            options.isSynchronous = false
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, dataUTI, _, _ in
                guard let data, !data.isEmpty else {
                    gate.resume(returning: nil)
                    return
                }
                let type = dataUTI.flatMap(UTType.init)
                let naming = isScreenshot
                    ? AttachmentPreparer.screenshotFilename(for: type)
                    : AttachmentPreparer.photoFilename(for: type)
                gate.resume(returning: RecentPhotoLoadedData(
                    data: data,
                    filename: naming.filename,
                    mimeType: naming.mimeType
                ))
            }
        }
    }
    #endif
}

#if !targetEnvironment(macCatalyst)
private final class PhotoLibraryChangeBox: NSObject, PHPhotoLibraryChangeObserver, @unchecked Sendable {
    private let onChange: @Sendable () -> Void

    init(onChange: @escaping @Sendable () -> Void) {
        self.onChange = onChange
    }

    func photoLibraryDidChange(_ changeInstance: PHChange) {
        onChange()
    }
}

/// Ensures PhotoKit's callback can never resume a Swift continuation more than once.
private final class OnceContinuation<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T, Never>?

    init(_ continuation: CheckedContinuation<T, Never>) {
        self.continuation = continuation
    }

    func resume(returning value: T) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(returning: value)
    }
}
#endif
