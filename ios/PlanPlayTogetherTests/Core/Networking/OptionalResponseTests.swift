import Foundation
import Testing
@testable import PlanPlayTogether

struct OptionalResponseTests {
    private func response(_ status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: URL(string: "https://example.com")!, statusCode: status, httpVersion: nil, headerFields: nil)!
    }

    @Test func noContentReadsAsNothing() throws {
        let rate = try ResponseReader().read(SuggestedRate?.self, data: Data(), response: response(204))
        #expect(rate == nil)
    }

    @Test func contentReadsAsTheValue() throws {
        let json = #"{"from":"JPY","to":"EUR","rate":"0.00610000","source":"ECB","asOf":"2026-12-17T15:00:00Z"}"#
        let rate = try ResponseReader().read(SuggestedRate?.self, data: Data(json.utf8), response: response(200))
        #expect(rate?.rate.string == "0.0061")
    }

    @Test func aRequiredValueWithoutContentIsAnError() {
        #expect(throws: APIError.self) {
            try ResponseReader().read(SuggestedRate.self, data: Data(), response: self.response(204))
        }
    }
}
