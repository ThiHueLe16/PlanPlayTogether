import Foundation

/// The upload flow of contract §5: request a slot → PUT the bytes to the signed URL with exactly its headers (and
/// no bearer token: the storage is not our API) → `complete`.
///
/// Slots count against 60 per user and hour, so they are spent carefully:
/// - the PUT is retried on passing network failures while the slot is valid;
/// - `complete` is retried for the same `mediaId` on passing failures (it is idempotent);
/// - `422 MEDIA_NOT_READY` re-sends the bytes to the same slot once;
/// - at most one more slot is requested per upload, and only when the first one expired.
/// A slot's validity is measured on the device clock from when it arrived (the server's `expiresAt` may be on a
/// clock that differs).
struct LiveMediaUploader: MediaUploader {
    /// How long a signed upload URL is valid (contract §5), and the safety margin kept before that.
    static let slotLifetime: TimeInterval = 600
    static let slotMargin: TimeInterval = 30

    /// URL errors that may pass within seconds; others (no host, TLS, offline) are reported at once.
    private static let passingErrors: Set<URLError.Code> = [
        .timedOut, .networkConnectionLost, .cannotConnectToHost, .dnsLookupFailed,
    ]

    /// A slot and when it stops being usable, on this device's clock.
    private struct ActiveSlot {
        let slot: UploadSlot
        let usableUntil: Date
    }

    private let api: APIClient
    private let storage: any HTTPTransport
    private let preparer: ImagePreparer
    private let attempts: Int
    private let retryPause: Duration
    private let now: @Sendable () -> Date

    /// - Parameter storage: for the PUT; give it its own session so cookies and caches never mix with the API's.
    init(
        api: APIClient,
        storage: any HTTPTransport = URLSessionTransport(session: URLSession(configuration: .ephemeral)),
        preparer: ImagePreparer = ImagePreparer(),
        attempts: Int = 3,
        retryPause: Duration = .seconds(1),
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.api = api
        self.storage = storage
        self.preparer = preparer
        self.attempts = max(attempts, 1)
        self.retryPause = retryPause
        self.now = now
    }

    func upload(_ imageData: Data, as kind: MediaKind) async throws(MediaUploadError) -> UploadedMedia {
        let image: PreparedImage
        do {
            image = try preparer.prepare(imageData, for: kind)
        } catch .unreadable {
            throw .unreadableImage
        } catch {
            throw .tooLarge
        }
        return try await upload(image, as: kind)
    }

    func upload(fileAt url: URL, as kind: MediaKind) async throws(MediaUploadError) -> UploadedMedia {
        let image: PreparedImage
        do {
            image = try preparer.prepare(contentsOf: url, for: kind)
        } catch .unreadable {
            throw .unreadableImage
        } catch {
            throw .tooLarge
        }
        return try await upload(image, as: kind)
    }

    // MARK: Flow

    private func upload(_ image: PreparedImage, as kind: MediaKind) async throws(MediaUploadError) -> UploadedMedia {
        var active = try await requestSlot(for: image, kind: kind)
        var spareSlots = 1
        var resends = 1
        while true {
            do {
                try await put(image, into: active)
            } catch .slotExpired where spareSlots > 0 {
                spareSlots -= 1
                active = try await requestSlot(for: image, kind: kind)
                continue
            } catch .storageRejected(status: 403) where spareSlots > 0 && isNearlyExpired(active) {
                // Signed URL expired on the storage's clock before ours.
                spareSlots -= 1
                active = try await requestSlot(for: image, kind: kind)
                continue
            }

            do {
                return try await complete(active.slot.mediaId)
            } catch .api(.server(let error)) where error.code == .mediaNotReady && resends > 0 {
                // The storage didn't keep the bytes: send them again (to a new slot if this one expired).
                resends -= 1
            }
        }
    }

    private func requestSlot(for image: PreparedImage, kind: MediaKind) async throws(MediaUploadError) -> ActiveSlot {
        let body = UploadRequestBody(kind: kind, contentType: image.contentType, sizeBytes: image.data.count)
        let slot: UploadSlot
        do {
            slot = try await api.send(MediaEndpoints.requestUpload(body))
        } catch .cancelled {
            throw .cancelled
        } catch {
            throw .api(error)
        }
        let usableUntil = now().addingTimeInterval(Self.slotLifetime - Self.slotMargin)
        return ActiveSlot(slot: slot, usableUntil: usableUntil)
    }

    private func isNearlyExpired(_ active: ActiveSlot) -> Bool {
        active.usableUntil.timeIntervalSince(now()) < 2 * Self.slotMargin
    }

    // MARK: PUT

    private func put(_ image: PreparedImage, into active: ActiveSlot) async throws(MediaUploadError) {
        let request = try storageRequest(for: image, slot: active.slot)
        var attempt = 1
        while true {
            guard now() < active.usableUntil else { throw .slotExpired }
            let response: HTTPURLResponse
            do throws(APIError) {
                (_, response) = try await storage.perform(request)
            } catch .cancelled {
                throw .cancelled
            } catch .transport(let code) where Self.passingErrors.contains(code) && attempt < attempts {
                attempt += 1
                try await pause(attempt - 1)
                continue
            } catch .transport(let code) {
                throw .transport(code)
            } catch {
                throw .transport(.unknown)
            }
            guard (200..<300).contains(response.statusCode) else {
                throw .storageRejected(status: response.statusCode)
            }
            return
        }
    }

    /// The signed headers exactly, except those URLSession manages itself (`Content-Length` from the body, `Host`).
    private func storageRequest(for image: PreparedImage, slot: UploadSlot) throws(MediaUploadError) -> URLRequest {
        let declaredLength = slot.headers.first { $0.key.lowercased() == "content-length" }.flatMap { Int($0.value) }
        guard declaredLength == nil || declaredLength == image.data.count else { throw .invalidSlot }

        var request = URLRequest(url: slot.uploadUrl, timeoutInterval: 60)
        request.httpMethod = slot.method
        for (name, value) in slot.headers where !["content-length", "host"].contains(name.lowercased()) {
            request.setValue(value, forHTTPHeaderField: name)
        }
        request.httpBody = image.data
        return request
    }

    // MARK: Complete

    private func complete(_ mediaId: String) async throws(MediaUploadError) -> UploadedMedia {
        var attempt = 1
        while true {
            do {
                return try await api.send(MediaEndpoints.complete(mediaId: mediaId))
            } catch .cancelled {
                throw .cancelled
            } catch let error where error.isRetryable && attempt < attempts {
                attempt += 1
                try await pause(attempt - 1)
            } catch {
                throw .api(error)
            }
        }
    }

    private func pause(_ step: Int) async throws(MediaUploadError) {
        do {
            try await Task.sleep(for: retryPause * step)
        } catch {
            throw .cancelled
        }
    }
}
