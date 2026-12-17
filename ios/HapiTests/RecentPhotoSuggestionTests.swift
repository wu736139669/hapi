import Foundation
import XCTest
@testable import Hapi

@MainActor
final class RecentPhotoSuggestionTests: XCTestCase {
    private final class StubProvider: RecentPhotoProviding, @unchecked Sendable {
        private let lock = NSLock()
        var status: RecentPhotoAuthorization = .authorized
        var requestedStatus: RecentPhotoAuthorization = .authorized
        var requestCount = 0
        var latestPhoto: RecentPhotoSuggestion?
        var fullImageByAssetId: [String: RecentPhotoLoadedData] = [:]
        var loadDelay: Duration = .zero
        private var changeHandler: (@Sendable () -> Void)?
        var observerRegisterCount = 0
        var observerUnregisterCount = 0

        func authorizationStatus() -> RecentPhotoAuthorization {
            lock.withLock { status }
        }

        func requestAuthorizationIfNeeded() async -> RecentPhotoAuthorization {
            lock.withLock {
                requestCount += 1
                status = requestedStatus
                return status
            }
        }

        func fetchLatestPhoto(since cutoff: Date) async -> RecentPhotoSuggestion? {
            lock.withLock {
                guard let latestPhoto, latestPhoto.createdAt >= cutoff else { return nil }
                return latestPhoto
            }
        }

        func loadFullImage(assetId: String) async -> RecentPhotoLoadedData? {
            let delay = lock.withLock { loadDelay }
            if delay > .zero {
                try? await Task.sleep(for: delay)
            }
            return lock.withLock { fullImageByAssetId[assetId] }
        }

        func observeLibraryChanges(onChange: @escaping @Sendable () -> Void) -> @Sendable () -> Void {
            lock.withLock {
                observerRegisterCount += 1
                changeHandler = onChange
            }
            return { [weak self] in
                guard let self else { return }
                self.lock.withLock {
                    self.observerUnregisterCount += 1
                    self.changeHandler = nil
                }
            }
        }

        func emitLibraryChange() {
            let handler = lock.withLock { changeHandler }
            handler?()
        }
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<200 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Timed out waiting for condition")
    }

    func testSurfacesRecentScreenshotAndIgnoresStalePhotos() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let provider = StubProvider()
        provider.latestPhoto = RecentPhotoSuggestion(
            assetId: "old-asset",
            createdAt: now.addingTimeInterval(-300),
            isScreenshot: true,
            thumbnailData: Data([0xFF, 0xD8])
        )
        let history = RecentPhotoSuggestionHistory()
        let controller = RecentPhotoSuggestionController(
            provider: provider,
            history: history,
            now: { now },
            recencyWindow: 120,
            autoDismissDuration: .seconds(10),
            allowsPermissionPrompt: false
        )

        controller.activate()
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertNil(controller.suggestion)

        provider.latestPhoto = RecentPhotoSuggestion(
            assetId: "fresh-screenshot",
            createdAt: now.addingTimeInterval(-15),
            isScreenshot: true,
            thumbnailData: Data([0xFF, 0xD8])
        )
        await controller.refreshNow()

        XCTAssertEqual(controller.suggestion?.assetId, "fresh-screenshot")
        XCTAssertEqual(controller.suggestion?.isScreenshot, true)
        controller.deactivate()
        XCTAssertEqual(provider.observerRegisterCount, 1)
        XCTAssertEqual(provider.observerUnregisterCount, 1)
    }

    func testManualDismissConsumesAssetSoItNeverRepops() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let provider = StubProvider()
        provider.latestPhoto = RecentPhotoSuggestion(
            assetId: "shot-1",
            createdAt: now.addingTimeInterval(-5),
            isScreenshot: true,
            thumbnailData: Data([0x01])
        )
        let history = RecentPhotoSuggestionHistory()
        let controller = RecentPhotoSuggestionController(
            provider: provider,
            history: history,
            now: { now },
            autoDismissDuration: .seconds(10),
            allowsPermissionPrompt: false
        )

        controller.activate()
        try await waitUntil { controller.suggestion?.assetId == "shot-1" }

        controller.dismiss()
        XCTAssertNil(controller.suggestion)
        XCTAssertTrue(history.contains("shot-1"))

        await controller.refreshNow()
        XCTAssertNil(controller.suggestion)
        controller.deactivate()
    }

    func testAutoDismissExpiresAndConsumesAsset() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let provider = StubProvider()
        provider.latestPhoto = RecentPhotoSuggestion(
            assetId: "shot-expire",
            createdAt: now.addingTimeInterval(-5),
            isScreenshot: false,
            thumbnailData: Data([0x02])
        )
        let history = RecentPhotoSuggestionHistory()
        let controller = RecentPhotoSuggestionController(
            provider: provider,
            history: history,
            now: { now },
            autoDismissDuration: .milliseconds(80),
            allowsPermissionPrompt: false
        )

        controller.activate()
        try await waitUntil { controller.suggestion?.assetId == "shot-expire" }
        try await waitUntil { controller.suggestion == nil }

        XCTAssertTrue(history.contains("shot-expire"))
        await controller.refreshNow()
        XCTAssertNil(controller.suggestion)
        controller.deactivate()
    }

    func testAttachDeliversPayloadClearsSuggestionAndCancelsAutoDismiss() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let provider = StubProvider()
        provider.latestPhoto = RecentPhotoSuggestion(
            assetId: "shot-attach",
            createdAt: now.addingTimeInterval(-10),
            isScreenshot: true,
            thumbnailData: Data([0x03])
        )
        provider.loadDelay = .milliseconds(120)
        provider.fullImageByAssetId["shot-attach"] = RecentPhotoLoadedData(
            data: Data("png-bytes".utf8),
            filename: "screenshot-20261217-064000.png",
            mimeType: "image/png"
        )
        let history = RecentPhotoSuggestionHistory()
        let controller = RecentPhotoSuggestionController(
            provider: provider,
            history: history,
            now: { now },
            autoDismissDuration: .milliseconds(60),
            allowsPermissionPrompt: false
        )

        controller.activate()
        try await waitUntil { controller.suggestion?.assetId == "shot-attach" }

        var attached: RecentPhotoLoadedData?
        var failed = false
        controller.attach(
            using: { loaded in attached = loaded },
            onFailure: { failed = true }
        )

        XCTAssertTrue(controller.isAttaching)
        try await waitUntil { !controller.isAttaching && attached != nil }

        XCTAssertFalse(failed)
        XCTAssertEqual(attached?.filename, "screenshot-20261217-064000.png")
        XCTAssertEqual(attached?.mimeType, "image/png")
        XCTAssertEqual(attached?.data, Data("png-bytes".utf8))
        XCTAssertNil(controller.suggestion)
        XCTAssertTrue(history.contains("shot-attach"))
        controller.deactivate()
    }

    func testLibraryChangeReplacesExistingSuggestionWithNewerScreenshot() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let provider = StubProvider()
        provider.latestPhoto = RecentPhotoSuggestion(
            assetId: "shot-first",
            createdAt: now.addingTimeInterval(-20),
            isScreenshot: true,
            thumbnailData: Data([0x04])
        )
        let history = RecentPhotoSuggestionHistory()
        let controller = RecentPhotoSuggestionController(
            provider: provider,
            history: history,
            now: { now },
            autoDismissDuration: .seconds(10),
            allowsPermissionPrompt: false
        )

        controller.activate()
        try await waitUntil { controller.suggestion?.assetId == "shot-first" }

        provider.latestPhoto = RecentPhotoSuggestion(
            assetId: "shot-second",
            createdAt: now.addingTimeInterval(-2),
            isScreenshot: true,
            thumbnailData: Data([0x05])
        )
        provider.emitLibraryChange()

        try await waitUntil { controller.suggestion?.assetId == "shot-second" }
        XCTAssertEqual(controller.suggestion?.assetId, "shot-second")
        controller.deactivate()
    }

    func testDoesNotPromptWhenPermissionPromptDisabled() async throws {
        let provider = StubProvider()
        provider.status = .notDetermined
        let controller = RecentPhotoSuggestionController(
            provider: provider,
            history: RecentPhotoSuggestionHistory(),
            allowsPermissionPrompt: false
        )

        controller.activate()
        try await Task.sleep(for: .milliseconds(50))

        XCTAssertEqual(provider.requestCount, 0)
        XCTAssertNil(controller.suggestion)
        controller.deactivate()
    }
}
