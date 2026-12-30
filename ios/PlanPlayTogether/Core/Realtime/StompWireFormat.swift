import Foundation

/// Encodes and decodes STOMP 1.2 frames (`COMMAND\nname:value\n\nbody\0`), including header escaping (all frames
/// but CONNECT/CONNECTED), `content-length` bodies, and heart-beats (a bare end-of-line between frames).
enum StompWireFormat {
    struct Malformed: Error, Equatable {
        let reason: String
    }

    private static let lineFeed: UInt8 = 0x0A
    private static let carriageReturn: UInt8 = 0x0D
    private static let nul: UInt8 = 0x00

    /// A heart-beat as sent by the client.
    static let heartbeat = "\n"

    /// The frame as the text of one WebSocket message. Adds `content-length` when the body is not empty.
    static func encode(_ frame: StompFrame) -> String {
        let escapes = escapesHeaders(frame.command)
        var text = frame.command + "\n"
        var headers = frame.headers
        if !frame.body.isEmpty, frame[header: "content-length"] == nil {
            headers.append(StompHeader("content-length", String(frame.body.count)))
        }
        for header in headers {
            text += (escapes ? escape(header.name) : header.name) + ":"
                + (escapes ? escape(header.value) : header.value) + "\n"
        }
        text += "\n" + String(decoding: frame.body, as: UTF8.self) + "\0"
        return text
    }

    /// Every frame in one WebSocket message; heart-beats yield none.
    static func decode(_ data: Data) throws(Malformed) -> [StompFrame] {
        let bytes = [UInt8](data)
        var frames: [StompFrame] = []
        var index = 0
        while index < bytes.count {
            if bytes[index] == lineFeed {
                index += 1
                continue
            }
            if bytes[index] == carriageReturn, index + 1 < bytes.count, bytes[index + 1] == lineFeed {
                index += 2
                continue
            }
            frames.append(try decodeFrame(bytes, from: &index))
        }
        return frames
    }

    private static func decodeFrame(_ bytes: [UInt8], from index: inout Int) throws(Malformed) -> StompFrame {
        let command = try readLine(bytes, from: &index)
        guard !command.isEmpty else { throw Malformed(reason: "empty command") }
        let escapes = escapesHeaders(command)

        var headers: [StompHeader] = []
        while true {
            let line = try readLine(bytes, from: &index)
            if line.isEmpty { break }
            guard let colon = line.firstIndex(of: ":") else { throw Malformed(reason: "header without ':'") }
            let name = String(line[..<colon])
            let value = String(line[line.index(after: colon)...])
            headers.append(escapes
                ? StompHeader(try unescape(name), try unescape(value))
                : StompHeader(name, value))
        }

        let frame = StompFrame(command, headers: headers)
        let body: ArraySlice<UInt8>
        if let lengthText = frame[header: "content-length"] {
            guard let length = Int(lengthText), length >= 0, index + length < bytes.count,
                  bytes[index + length] == nul else { throw Malformed(reason: "bad content-length") }
            body = bytes[index..<(index + length)]
            index += length + 1
        } else {
            guard let end = bytes[index...].firstIndex(of: nul) else { throw Malformed(reason: "missing NUL") }
            body = bytes[index..<end]
            index = end + 1
        }
        return StompFrame(command, headers: headers, body: Data(body))
    }

    private static func readLine(_ bytes: [UInt8], from index: inout Int) throws(Malformed) -> String {
        guard let end = bytes[index...].firstIndex(of: lineFeed) else { throw Malformed(reason: "missing end of line") }
        var line = bytes[index..<end]
        if line.last == carriageReturn {
            line = line.dropLast()
        }
        index = end + 1
        guard let text = String(bytes: line, encoding: .utf8) else { throw Malformed(reason: "not UTF-8") }
        return text
    }

    private static func escapesHeaders(_ command: String) -> Bool {
        command != "CONNECT" && command != "CONNECTED"
    }

    /// Works on Unicode scalars: as a `Character`, "\r\n" is one grapheme and would slip through.
    private static func escape(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\\": out.append(contentsOf: "\\\\".unicodeScalars)
            case "\n": out.append(contentsOf: "\\n".unicodeScalars)
            case "\r": out.append(contentsOf: "\\r".unicodeScalars)
            case ":": out.append(contentsOf: "\\c".unicodeScalars)
            default: out.append(scalar)
            }
        }
        return String(out)
    }

    private static func unescape(_ text: String) throws(Malformed) -> String {
        var out = String.UnicodeScalarView()
        var iterator = text.unicodeScalars.makeIterator()
        while let scalar = iterator.next() {
            guard scalar == "\\" else {
                out.append(scalar)
                continue
            }
            switch iterator.next() {
            case "\\": out.append("\\")
            case "n": out.append("\n")
            case "r": out.append("\r")
            case "c": out.append(":")
            default: throw Malformed(reason: "undefined escape")
            }
        }
        return String(out)
    }
}
