import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking  // URLSession types live here on Linux
#endif

/// Byte-level download progress for streaming binary fetches (generated media).
public struct HTTPDownloadProgress: Equatable, Sendable {
    public let receivedBytes: Int64
    public let expectedBytes: Int64?

    public init(receivedBytes: Int64, expectedBytes: Int64?) {
        self.receivedBytes = max(0, receivedBytes)
        self.expectedBytes = expectedBytes.flatMap { $0 > 0 ? $0 : nil }
    }

    public var fraction: Double? {
        guard let expectedBytes, expectedBytes > 0 else { return nil }
        return min(1, max(0, Double(receivedBytes) / Double(expectedBytes)))
    }
}

/// Seam between the client stack and the actual HTTP transport.
///
/// `APIClient` and `AuthManager` speak only to this protocol, so tests inject
/// a recording/scripted performer instead of resorting to `URLProtocol`
/// tricks. The production implementation wraps `URLSession`.
public protocol HTTPPerforming: Sendable {
    /// Executes one HTTP exchange. Implementations must not throw on non-2xx
    /// statuses — status handling (401 refresh, `APIError`) belongs to the
    /// caller. Throw only for transport-level failures (`URLError`).
    func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)

    /// Executes one HTTP exchange while reporting incremental download progress
    /// when supported by the transport.
    func perform(
        _ request: URLRequest,
        onProgress: (@Sendable (HTTPDownloadProgress) -> Void)?
    ) async throws -> (Data, HTTPURLResponse)
}

extension HTTPPerforming {
    public func perform(
        _ request: URLRequest,
        onProgress: (@Sendable (HTTPDownloadProgress) -> Void)?
    ) async throws -> (Data, HTTPURLResponse) {
        let result = try await perform(request)
        if let onProgress {
            let count = Int64(result.0.count)
            onProgress(HTTPDownloadProgress(receivedBytes: count, expectedBytes: count > 0 ? count : nil))
        }
        return result
    }
}

/// Production `HTTPPerforming` backed by `URLSession`.
public struct URLSessionHTTPPerformer: HTTPPerforming {
    public let session: URLSession

    public init(session: URLSession) {
        self.session = session
    }

    /// Shared instance used by default across the client stack, so every
    /// consumer benefits from one connection pool and one URL cache.
    public static let shared = URLSessionHTTPPerformer(session: makeDefaultSession())

    /// `URLSession` configured for the hub protocol.
    ///
    /// The 256 MB disk cache exists chiefly for generated images: the hub
    /// serves them with `ETag` + `Cache-Control: private, max-age=31536000,
    /// immutable`, so `URLCache` answers repeats locally (and revalidates via
    /// `If-None-Match`/304 without the hub's CLI round-trip). Streaming gzip
    /// decompression of JSON responses is transparent in `URLSession`.
    public static func makeDefaultSession() -> URLSession {
        let configuration = URLSessionConfiguration.default
        #if canImport(FoundationNetworking)
        // corelibs-foundation only ships the legacy `diskPath:` initializer.
        configuration.urlCache = URLCache(
            memoryCapacity: 32 * 1024 * 1024,
            diskCapacity: 256 * 1024 * 1024,
            diskPath: nil
        )
        #else
        configuration.urlCache = URLCache(
            memoryCapacity: 32 * 1024 * 1024,
            diskCapacity: 256 * 1024 * 1024,
            directory: nil
        )
        #endif
        configuration.requestCachePolicy = .useProtocolCachePolicy
        return URLSession(configuration: configuration)
    }

    public func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        return (data, http)
    }

    public func perform(
        _ request: URLRequest,
        onProgress: (@Sendable (HTTPDownloadProgress) -> Void)?
    ) async throws -> (Data, HTTPURLResponse) {
        guard let onProgress else {
            return try await perform(request)
        }
        #if canImport(FoundationNetworking)
        let result = try await perform(request)
        let count = Int64(result.0.count)
        onProgress(HTTPDownloadProgress(receivedBytes: count, expectedBytes: count > 0 ? count : nil))
        return result
        #else
        let delegate = URLSessionDownloadProgressDelegate(onProgress: onProgress)
        defer { delegate.invalidate() }
        let (data, response) = try await session.data(for: request, delegate: delegate)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        let count = Int64(data.count)
        let expected = http.expectedContentLength > 0 ? http.expectedContentLength : (count > 0 ? count : nil)
        onProgress(HTTPDownloadProgress(receivedBytes: count, expectedBytes: expected))
        return (data, http)
        #endif
    }
}

#if !canImport(FoundationNetworking)
private final class URLSessionDownloadProgressDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let onProgress: @Sendable (HTTPDownloadProgress) -> Void
    private let lock = NSLock()
    private var receivedObservation: NSKeyValueObservation?
    private var expectedObservation: NSKeyValueObservation?
    private var lastReportedBytes: Int64 = -1
    private var lastReportedExpected: Int64?
    private var lastReportUptime: TimeInterval = 0

    init(onProgress: @escaping @Sendable (HTTPDownloadProgress) -> Void) {
        self.onProgress = onProgress
    }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        let receivedObs = task.observe(\.countOfBytesReceived, options: [.new]) { [weak self] task, _ in
            self?.emit(received: task.countOfBytesReceived, expected: task.countOfBytesExpectedToReceive)
        }
        let expectedObs = task.observe(\.countOfBytesExpectedToReceive, options: [.new]) { [weak self] task, _ in
            self?.emit(received: task.countOfBytesReceived, expected: task.countOfBytesExpectedToReceive)
        }
        lock.withLock {
            receivedObservation = receivedObs
            expectedObservation = expectedObs
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        invalidate()
    }

    func invalidate() {
        let (r, e) = lock.withLock { () -> (NSKeyValueObservation?, NSKeyValueObservation?) in
            let pair = (receivedObservation, expectedObservation)
            receivedObservation = nil
            expectedObservation = nil
            return pair
        }
        r?.invalidate()
        e?.invalidate()
    }

    private func emit(received: Int64, expected: Int64) {
        let normalizedExpected: Int64? = expected > 0 ? expected : nil
        let now = ProcessInfo.processInfo.systemUptime
        let shouldReport: Bool = lock.withLock {
            let expectedChanged = normalizedExpected != lastReportedExpected
            let finished = normalizedExpected != nil && received >= normalizedExpected!
            let bytesDelta = received - lastReportedBytes
            let timeDelta = now - lastReportUptime
            guard expectedChanged || finished || lastReportedBytes < 0 || bytesDelta >= 32 * 1024 || timeDelta >= 0.05 else {
                return false
            }
            if received == lastReportedBytes && !expectedChanged {
                return false
            }
            lastReportedBytes = received
            lastReportedExpected = normalizedExpected
            lastReportUptime = now
            return true
        }
        if shouldReport {
            onProgress(HTTPDownloadProgress(receivedBytes: received, expectedBytes: normalizedExpected))
        }
    }
}
#endif

/// JSON coders shared by the whole transport layer so wire behavior is
/// uniform (and request bodies are byte-stable for tests).
public enum HapiJSON {
    /// Wire fields are camelCase and dates are epoch-ms integers, so the
    /// default strategies are exactly right.
    public static let decoder = JSONDecoder()

    /// `sortedKeys` makes encoded bodies deterministic;
    /// `withoutEscapingSlashes` keeps embedded paths readable.
    public static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }()
}
