import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking  // URLSession types live here on Linux
#endif
import HapiProtocol

/// Generated images and message-attachment uploads
/// (`docs/api/client-contract/rest.md`).
extension APIClient {
    /// `GET /api/sessions/:id/generated-images/:imageId` — raw bytes.
    ///
    /// The image id is a content fingerprint doubling as the `ETag`, and the
    /// hub sends `Cache-Control: private, max-age=31536000, immutable`, so
    /// the configured `URLCache` (see ``URLSessionHTTPPerformer``) serves
    /// repeats locally and revalidates with `If-None-Match` transparently.
    public func generatedImage(
        sessionId: String,
        imageId: String,
        onProgress: (@Sendable (HTTPDownloadProgress) -> Void)? = nil
    ) async throws -> (data: Data, mimeType: String?) {
        let (data, response) = try await requestBytes(
            "/api/sessions/\(encodePathComponent(sessionId))/generated-images/\(encodePathComponent(imageId))",
            onProgress: onProgress
        )
        return (data, response.value(forHTTPHeaderField: "Content-Type"))
    }

    /// `POST /api/sessions/:id/upload` — JSON + base64, **not** multipart.
    /// Decoded size limit 50 MB (413 above). Requires an active session.
    /// Pass the returned `path` in the `attachments` metadata of a
    /// subsequent send-message.
    public func uploadFile(
        sessionId: String,
        filename: String,
        data: Data,
        mimeType: String
    ) async throws -> UploadFileResponse {
        try await request(
            .post,
            "/api/sessions/\(encodePathComponent(sessionId))/upload",
            body: UploadFileRequest(
                filename: filename,
                content: data.base64EncodedString(),
                mimeType: mimeType
            )
        )
    }

    /// `POST /api/sessions/:id/uploads` — initialize a chunked upload session.
    public func initChunkedUpload(
        sessionId: String,
        filename: String,
        size: Int,
        mimeType: String
    ) async throws -> InitChunkedUploadResponse {
        try await request(
            .post,
            "/api/sessions/\(encodePathComponent(sessionId))/uploads",
            body: InitChunkedUploadRequest(
                filename: filename,
                size: size,
                mimeType: mimeType
            )
        )
    }

    /// `POST /api/sessions/:id/uploads/:uploadId/chunk?index=N` — raw binary chunk.
    public func uploadFileChunk(
        sessionId: String,
        uploadId: String,
        index: Int,
        data: Data
    ) async throws -> UploadChunkResponse {
        try await request(
            .post,
            "/api/sessions/\(encodePathComponent(sessionId))/uploads/\(encodePathComponent(uploadId))/chunk",
            query: [URLQueryItem(name: "index", value: String(index))],
            rawBody: data,
            contentType: "application/octet-stream"
        )
    }

    /// `POST /api/sessions/:id/uploads/:uploadId/finalize` — assemble uploaded chunks.
    public func finalizeChunkedUpload(
        sessionId: String,
        uploadId: String
    ) async throws -> UploadFileResponse {
        try await request(
            .post,
            "/api/sessions/\(encodePathComponent(sessionId))/uploads/\(encodePathComponent(uploadId))/finalize"
        )
    }

    /// `POST /api/sessions/:id/uploads/:uploadId/abort` — best-effort cleanup for cancelled/failed chunked upload.
    @discardableResult
    public func abortChunkedUpload(
        sessionId: String,
        uploadId: String
    ) async throws -> AbortChunkedUploadResponse {
        try await request(
            .post,
            "/api/sessions/\(encodePathComponent(sessionId))/uploads/\(encodePathComponent(uploadId))/abort"
        )
    }

    /// `POST /api/sessions/:id/upload/delete` — removes a pending upload.
    public func deleteUpload(sessionId: String, path: String) async throws -> DeleteUploadResponse {
        struct DeleteUploadRequest: Encodable {
            let path: String
        }
        return try await request(
            .post,
            "/api/sessions/\(encodePathComponent(sessionId))/upload/delete",
            body: DeleteUploadRequest(path: path)
        )
    }
}
