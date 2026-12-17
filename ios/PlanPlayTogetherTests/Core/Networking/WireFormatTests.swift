import Foundation
import Testing
@testable import PlanPlayTogether

struct WireFormatTests {
    /// (idem) bodies are hashed byte for byte by the server: the same body must always encode the same.
    @Test func encodingIsStableForIdempotentRetries() throws {
        let body = CreatePlanBody(
            title: "Lisbon", description: "Trams", destination: "Lisbon", startDate: CalendarDate("2026-12-12")!,
            endDate: CalendarDate("2026-12-14")!, currency: "EUR", coverMediaId: "m-1")
        let encoder = JSONCoding.encoder()
        let first = try encoder.encode(body)
        for _ in 0..<20 {
            #expect(try JSONCoding.encoder().encode(body) == first)
        }
        let text = String(decoding: first, as: UTF8.self)
        #expect(text.hasPrefix(#"{"coverMediaId""#))
    }

    private struct Stamped: Codable, Equatable {
        let at: Date
    }

    @Test(arguments: ["2026-12-13T11:00:00Z", "2026-12-13T11:00:00.123456Z", "2026-12-13T12:00:00+01:00"])
    func decodesInstantsWithAndWithoutFractionalSeconds(text: String) throws {
        let decoded = try JSONCoding.decoder().decode(Stamped.self, from: Data(#"{"at":"\#(text)"}"#.utf8))
        #expect(abs(decoded.at.timeIntervalSince1970 - 1_797_159_600) < 1)
    }

    @Test func encodesInstantsAsUTCWithoutFraction() throws {
        let data = try JSONCoding.encoder().encode(Stamped(at: Date(timeIntervalSince1970: 1_797_159_600)))
        #expect(String(data: data, encoding: .utf8) == #"{"at":"2026-12-13T11:00:00Z"}"#)
    }

    @Test func rejectsANonInstant() {
        #expect(throws: DecodingError.self) {
            try JSONCoding.decoder().decode(Stamped.self, from: Data(#"{"at":"13.12.2026"}"#.utf8))
        }
    }

    @Test func cursorPageWithoutNextCursorIsTheLastPage() throws {
        let last = try JSONCoding.decoder().decode(CursorPage<String>.self, from: Data(#"{"items":["a"]}"#.utf8))
        #expect(!last.hasMore)
        #expect(last.nextPage() == nil)

        let more = try JSONCoding.decoder().decode(
            CursorPage<String>.self, from: Data(#"{"items":["a","b"],"nextCursor":"c2"}"#.utf8))
        #expect(more.items == ["a", "b"])
        #expect(more.nextPage(limit: 50) == PageRequest(cursor: "c2", limit: 50))
    }

    @Test func pageRequestClampsTheLimit() {
        #expect(PageRequest(limit: 500).limit == 100)
        #expect(PageRequest(limit: 0).limit == 1)
        #expect(PageRequest().queryItems == [URLQueryItem(name: "limit", value: "30")])
        #expect(PageRequest(cursor: "x").queryItems.first == URLQueryItem(name: "cursor", value: "x"))
    }

    @Test func jsonValueKeepsLargeIntegersExact() throws {
        let value = try JSONDecoder().decode(JSONValue.self, from: Data(#"{"n":9007199254740993,"f":1.5}"#.utf8))
        #expect(value["n"]?.int64Value == 9_007_199_254_740_993)
        #expect(value["f"]?.int64Value == nil)
        #expect(value["missing"] == nil)
    }

    @Test(arguments: [("30", 30), (" 0 ", 0), ("-1", nil), ("Wed, 21 Oct 2026 07:28:00 GMT", nil)] as [(String, Int?)])
    func readsRetryAfterSeconds(header: String, expected: Int?) {
        #expect(RetryAfter.seconds(from: header) == expected)
    }

    @Test func idempotencyKeysAreFreshLowercaseUUIDs() {
        let first = IdempotencyKey()
        #expect(first != IdempotencyKey())
        #expect(UUID(uuidString: first.value) != nil)
        #expect(first.value == first.value.lowercased())
    }
}
