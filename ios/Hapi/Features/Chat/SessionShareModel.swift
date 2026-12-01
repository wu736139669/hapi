import Foundation
import HapiClient
import HapiProtocol
import Observation

/// Endpoint seam so the sheet's state machine is testable without HTTP.
struct SessionShareService {
    var load: @Sendable (String) async throws -> SessionShare?
    var create: @Sendable (String) async throws -> SessionShareCreateResponse
    var revoke: @Sendable (String) async throws -> Void
}

/// One session's public-share lifecycle. The access code is only returned by
/// the create response, so it lives here until this chat closes.
@MainActor @Observable
final class SessionShareModel {
    let sessionId: String
    let baseURL: URL
    private let service: SessionShareService

    private(set) var share: SessionShare?
    private(set) var accessCode: String?
    private(set) var isLoading = false
    private(set) var isCreating = false
    private(set) var isRevoking = false
    private(set) var errorMessage: String?
    @ObservationIgnored private var hasLoaded = false

    init(sessionId: String, baseURL: URL, service: SessionShareService) {
        self.sessionId = sessionId
        self.baseURL = baseURL
        self.service = service
    }

    var shareURL: URL? {
        share.flatMap {
            SessionShareLink.url(baseURL: baseURL, shareToken: $0.shareToken)
        }
    }

    /// The sheet can be dismissed and reopened; do not wipe a code that was
    /// shown by an earlier create response.
    func loadIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await load()
    }

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            share = try await service.load(sessionId)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func create() async {
        guard !isCreating else { return }
        isCreating = true
        errorMessage = nil
        defer { isCreating = false }
        do {
            let created = try await service.create(sessionId)
            share = created.share
            accessCode = created.accessCode
            hasLoaded = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func revoke() async {
        guard let share, !isRevoking else { return }
        isRevoking = true
        errorMessage = nil
        defer { isRevoking = false }
        do {
            try await service.revoke(share.id)
            self.share = nil
            accessCode = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
