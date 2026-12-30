import Foundation
import Testing
@testable import PlanPlayTogether

struct StompWireFormatTests {
    @Test func encodesHeadersEscapedAndAddsContentLength() {
        let frame = StompFrame("SEND", headers: [StompHeader("destination", "/app/a:b\nc\\d")], body: Data("é{}".utf8))
        #expect(StompWireFormat.encode(frame) == "SEND\ndestination:/app/a\\cb\\nc\\\\d\ncontent-length:4\n\né{}\0")
    }

    @Test func connectHeadersAreNotEscaped() {
        let frame = StompFrame("CONNECT", headers: [StompHeader("host", "a:b")])
        #expect(StompWireFormat.encode(frame) == "CONNECT\nhost:a:b\n\n\0")
    }

    @Test func roundTripsEscapedHeaders() throws {
        let frame = StompFrame("MESSAGE", headers: [StompHeader("note", "x:y\r\n\\")], body: Data("hi".utf8))
        let decoded = try StompWireFormat.decode(Data(StompWireFormat.encode(frame).utf8))
        #expect(decoded.first?[header: "note"] == "x:y\r\n\\")
        #expect(decoded.first?.body == Data("hi".utf8))
    }

    @Test func contentLengthBodiesMayContainNul() throws {
        let data = Data("MESSAGE\ncontent-length:3\n\na\0b\0".utf8)
        let frames = try StompWireFormat.decode(data)
        #expect(frames.first?.body == Data([0x61, 0x00, 0x62]))
    }

    @Test func heartbeatsAndSeveralFramesInOneMessage() throws {
        #expect(try StompWireFormat.decode(Data("\n".utf8)).isEmpty)
        #expect(try StompWireFormat.decode(Data("\r\n\n".utf8)).isEmpty)
        let frames = try StompWireFormat.decode(Data("\nRECEIPT\r\nreceipt-id:sub-1\r\n\r\n\0\nMESSAGE\na:1\na:2\n\nx\0\n".utf8))
        #expect(frames.map(\.command) == ["RECEIPT", "MESSAGE"])
        #expect(frames[0][header: "receipt-id"] == "sub-1")
        #expect(frames[1][header: "a"] == "1")
        #expect(frames[1].body == Data("x".utf8))
    }

    @Test(arguments: ["MESSAGE\n\nno nul", "MESSAGE\nbad:\\x\n\n\0", "MESSAGE\nnocolon\n\n\0", "MESSAGE\ncontent-length:9\n\nab\0"])
    func rejectsMalformedFrames(text: String) {
        #expect(throws: StompWireFormat.Malformed.self) { try StompWireFormat.decode(Data(text.utf8)) }
    }
}
