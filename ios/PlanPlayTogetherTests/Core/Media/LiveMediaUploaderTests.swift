import Foundation
import os
import Testing
@testable import PlanPlayTogether

struct LiveMediaUploaderTests {
    private static let baseURL = URL(string: "http://localhost:8080/api/v1")!
    private static let tokens = AuthTokens(
        accessToken: "access-1", refreshToken: "refresh-1", accessTokenExpiresAt: .distantFuture)
    private static let image = TestImages.jpeg(width: 120, height: 80)

    /// A slot answer whose signed Content-Length is the requested `sizeBytes`, like the server's.
    private static func slot(_ mediaId: String, for request: URLRequest, length: Int? = nil) -> (Data, HTTPURLResponse) {
        let body = (try? JSONSerialization.jsonObject(with: request.httpBody ?? Data())) as? [String: Any]
        let size = length ?? (body?["sizeBytes"] as? Int ?? 0)
        let json = #"{"mediaId":"\#(mediaId)","uploadUrl":"http://localhost:3900/ppt-media/upload/\#(mediaId)?X-Amz-Signature=secret","method":"PUT","headers":{"Content-Type":"image/jpeg","Content-Length":"\#(size)"},"expiresAt":"2030-01-01T00:00:00Z"}"#
        return ScriptedTransport.reply(201, json, for: request)
    }

    private static func ready(_ mediaId: String, for request: URLRequest) -> (Data, HTTPURLResponse) {
        ScriptedTransport.reply(
            200, #"{"mediaId":"\#(mediaId)","status":"READY","url":"http://localhost:3900/ppt-media/\#(mediaId)?sig=x"}"#,
            for: request)
    }

    /// An API that hands out m1, m2, … and completes whatever it is asked to.
    private static func api(
        complete: @escaping @Sendable (String, URLRequest) async throws -> (Data, HTTPURLResponse) = { ready($0, for: $1) }
    ) -> ScriptedTransport {
        let slots = OSAllocatedUnfairLock(initialState: 0)
        return ScriptedTransport { request in
            let path = request.url!.path()
            if path.hasSuffix("/media/uploads") {
                let number = slots.withLock { count in count += 1; return count }
                return slot("m\(number)", for: request)
            }
            let mediaId = path.split(separator: "/").dropLast().last.map(String.init) ?? ""
            return try await complete(mediaId, request)
        }
    }

    private func uploader(
        api: ScriptedTransport, storage: ScriptedTransport, clock: TestClock = TestClock(), attempts: Int = 3
    ) -> LiveMediaUploader {
        let session = AuthSession(store: InMemoryTokenStore(Self.tokens), baseURL: Self.baseURL, transport: api)
        let client = APIClient(baseURL: Self.baseURL, transport: api, session: session)
        return LiveMediaUploader(
            api: client, storage: storage, attempts: attempts, retryPause: .milliseconds(1), now: { clock.now })
    }

    // MARK: Happy path

    @Test func requestsASlotPutsTheBytesWithItsSignedHeadersAndCompletes() async throws {
        let api = Self.api()
        let storage = ScriptedTransport { ScriptedTransport.reply(200, for: $0) }

        let media = try await uploader(api: api, storage: storage).upload(Self.image, as: .receipt)

        #expect(media.mediaId == "m1")
        #expect(!String(describing: media).contains("sig"))
        let slotRequest = try #require(api.requests(to: "/media/uploads").first)
        let body = try JSONSerialization.jsonObject(with: try #require(slotRequest.httpBody)) as? [String: Any]
        #expect(body?["kind"] as? String == "RECEIPT")
        #expect(body?["contentType"] as? String == "image/jpeg")
        let put = try #require(storage.requests.first)
        #expect(body?["sizeBytes"] as? Int == put.httpBody?.count)
        #expect(put.httpMethod == "PUT")
        #expect(put.url?.absoluteString.hasPrefix("http://localhost:3900/ppt-media/upload/m1") == true)
        #expect(put.value(forHTTPHeaderField: "Content-Type") == "image/jpeg")
        // URLSession sets Content-Length from the body; the signed value was checked against it.
        #expect(put.value(forHTTPHeaderField: "Content-Length") == nil)
        #expect(put.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(api.requests(to: "/media/m1/complete").count == 1)
    }

    @Test func aSlotSignedForAnotherLengthIsRefusedBeforeUploading() async throws {
        let api = ScriptedTransport { Self.slot("m1", for: $0, length: 1) }
        let storage = ScriptedTransport { ScriptedTransport.reply(200, for: $0) }

        await #expect(throws: MediaUploadError.invalidSlot) {
            try await uploader(api: api, storage: storage).upload(Self.image, as: .receipt)
        }
        #expect(storage.requests.isEmpty)
    }

    // MARK: PUT retries

    @Test func retriesThePutOnPassingNetworkFailures() async throws {
        let failures = OSAllocatedUnfairLock(initialState: 2)
        let storage = ScriptedTransport { request in
            if failures.withLock({ count in defer { count -= 1 }; return count > 0 }) {
                throw URLError(.networkConnectionLost)
            }
            return ScriptedTransport.reply(200, for: request)
        }

        _ = try await uploader(api: Self.api(), storage: storage).upload(Self.image, as: .eventPhoto)

        #expect(storage.requests.count == 3)
    }

    @Test func givesUpAfterTheLastPutAttempt() async throws {
        let api = Self.api()
        let storage = ScriptedTransport { _ in throw URLError(.timedOut) }

        await #expect(throws: MediaUploadError.transport(.timedOut)) {
            try await uploader(api: api, storage: storage, attempts: 2).upload(Self.image, as: .eventPhoto)
        }
        #expect(storage.requests.count == 2)
        #expect(api.requests(to: "/complete").isEmpty)
    }

    @Test func lastingNetworkErrorsAreNotRetried() async throws {
        let storage = ScriptedTransport { _ in throw URLError(.cannotFindHost) }

        await #expect(throws: MediaUploadError.transport(.cannotFindHost)) {
            try await uploader(api: Self.api(), storage: storage).upload(Self.image, as: .eventPhoto)
        }
        #expect(storage.requests.count == 1)
    }

    @Test func aRefusedPutIsNotCompleted() async throws {
        let api = Self.api()
        let storage = ScriptedTransport { ScriptedTransport.reply(403, "<Error>SignatureDoesNotMatch</Error>", for: $0) }

        await #expect(throws: MediaUploadError.storageRejected(status: 403)) {
            try await uploader(api: api, storage: storage).upload(Self.image, as: .proof)
        }
        #expect(storage.requests.count == 1)
        #expect(api.requests(to: "/media/uploads").count == 1)
        #expect(api.requests(to: "/complete").isEmpty)
    }

    // MARK: Slot expiry

    @Test func anExpiredSlotIsReplacedOnceBeforeTheNextPut() async throws {
        let clock = TestClock()
        let api = Self.api()
        let attempts = OSAllocatedUnfairLock(initialState: 0)
        let storage = ScriptedTransport { request in
            if attempts.withLock({ count in count += 1; return count }) == 1 {
                clock.advance(by: 600) // the first try hangs until the URL is no longer valid
                throw URLError(.timedOut)
            }
            return ScriptedTransport.reply(200, for: request)
        }

        let media = try await uploader(api: api, storage: storage, clock: clock).upload(Self.image, as: .chatImage)

        #expect(media.mediaId == "m2")
        #expect(api.requests(to: "/media/uploads").count == 2)
        #expect(storage.requests.map { $0.url!.path() } == ["/ppt-media/upload/m1", "/ppt-media/upload/m2"])
    }

    @Test func aSecondExpiredSlotFails() async throws {
        let clock = TestClock()
        let storage = ScriptedTransport { _ in
            clock.advance(by: 600)
            throw URLError(.timedOut)
        }

        await #expect(throws: MediaUploadError.slotExpired) {
            try await uploader(api: Self.api(), storage: storage, clock: clock).upload(Self.image, as: .chatImage)
        }
        #expect(storage.requests.count == 2)
    }

    @Test func aForbiddenPutNearExpiryGetsANewSlot() async throws {
        let clock = TestClock()
        let api = Self.api()
        let storage = ScriptedTransport { request in
            if request.url!.path().hasSuffix("/m1") {
                clock.advance(by: 545) // a slow PUT: the storage's clock says the URL expired
                return ScriptedTransport.reply(403, "<Error>Request has expired</Error>", for: request)
            }
            return ScriptedTransport.reply(200, for: request)
        }

        let media = try await uploader(api: api, storage: storage, clock: clock).upload(Self.image, as: .eventPhoto)

        #expect(media.mediaId == "m2")
        #expect(api.requests(to: "/media/uploads").count == 2)
    }

    // MARK: Complete

    @Test func aNetworkFailureOnCompleteRetriesTheSameUpload() async throws {
        let failures = OSAllocatedUnfairLock(initialState: 1)
        let api = Self.api { mediaId, request in
            if failures.withLock({ count in defer { count -= 1 }; return count > 0 }) {
                throw URLError(.networkConnectionLost)
            }
            return Self.ready(mediaId, for: request)
        }
        let storage = ScriptedTransport { ScriptedTransport.reply(200, for: $0) }

        let media = try await uploader(api: api, storage: storage).upload(Self.image, as: .eventPhoto)

        #expect(media.mediaId == "m1")
        #expect(api.requests(to: "/media/uploads").count == 1)
        #expect(storage.requests.count == 1)
        #expect(api.requests(to: "/media/m1/complete").count == 2)
    }

    @Test func mediaNotReadyResendsToTheSameSlot() async throws {
        let notReady = OSAllocatedUnfairLock(initialState: 1)
        let api = Self.api { mediaId, request in
            if notReady.withLock({ count in defer { count -= 1 }; return count > 0 }) {
                return ScriptedTransport.reply(422, ScriptedTransport.errorBody("MEDIA_NOT_READY"), for: request)
            }
            return Self.ready(mediaId, for: request)
        }
        let storage = ScriptedTransport { ScriptedTransport.reply(200, for: $0) }

        let media = try await uploader(api: api, storage: storage).upload(Self.image, as: .chatImage)

        #expect(media.mediaId == "m1")
        #expect(api.requests(to: "/media/uploads").count == 1)
        #expect(storage.requests.map { $0.url!.path() } == ["/ppt-media/upload/m1", "/ppt-media/upload/m1"])
    }

    @Test func mediaNotReadyTwiceFails() async throws {
        let api = Self.api { _, request in
            ScriptedTransport.reply(422, ScriptedTransport.errorBody("MEDIA_NOT_READY"), for: request)
        }
        let storage = ScriptedTransport { ScriptedTransport.reply(200, for: $0) }

        let error = await #expect(throws: MediaUploadError.self) {
            try await uploader(api: api, storage: storage).upload(Self.image, as: .chatImage)
        }
        #expect(error.map { if case .api(let api) = $0 { api.code == .mediaNotReady } else { false } } == true)
        #expect(api.requests(to: "/media/uploads").count == 1)
        #expect(storage.requests.count == 2)
    }

    // MARK: Refusals and cancellation

    @Test func rateLimitedSlotRequestsKeepRetryAfter() async throws {
        let api = ScriptedTransport {
            ScriptedTransport.reply(429, ScriptedTransport.errorBody("RATE_LIMITED"), headers: ["Retry-After": "120"], for: $0)
        }
        let storage = ScriptedTransport { ScriptedTransport.reply(200, for: $0) }

        let error = await #expect(throws: MediaUploadError.self) {
            try await uploader(api: api, storage: storage, attempts: 1).upload(Self.image, as: .avatar)
        }
        guard case .api(let apiError) = error else {
            Issue.record("Expected an API error, got \(String(describing: error))")
            return
        }
        #expect(apiError.serverError?.retryAfterSeconds == 120)
        #expect(storage.requests.isEmpty)
    }

    @Test func cancellingDuringThePutStopsWithoutCompleting() async throws {
        let gate = Gate()
        let api = Self.api()
        let storage = ScriptedTransport { request in
            await gate.pass()
            try Task.checkCancellation()
            return ScriptedTransport.reply(200, for: request)
        }
        let uploader = uploader(api: api, storage: storage)

        let task = Task { try await uploader.upload(Self.image, as: .eventPhoto) }
        await gate.waitUntilReached()
        task.cancel()
        gate.open()

        await #expect(throws: MediaUploadError.cancelled) { try await task.value }
        #expect(api.requests(to: "/complete").isEmpty)
    }

    @Test func unreadableImagesNeverReachTheServer() async throws {
        let api = Self.api()
        let storage = ScriptedTransport { ScriptedTransport.reply(200, for: $0) }

        await #expect(throws: MediaUploadError.unreadableImage) {
            try await uploader(api: api, storage: storage).upload(Data("nope".utf8), as: .avatar)
        }
        #expect(api.requests.isEmpty)
    }
}
