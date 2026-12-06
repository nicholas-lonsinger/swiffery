/// The tokens of an old-style (OpenStep) property list, the format of `project.pbxproj`, as CoreFoundation's
/// old-style reader splits them, with comments skipped.
struct OpenStepTokens {
    enum Token: Equatable {
        /// A quoted or unquoted string, its escapes decoded.
        case string(String)
        /// A `<…>` block of hex digits.
        case data
        /// One of `{ } ( ) = ; ,`.
        case punctuation(UInt8)
    }

    private let bytes: ArraySlice<UInt8>
    private var index: Int
    /// The 1-based line `index` is on; `\n`, `\r` and `\r\n` each end a line.
    private(set) var line = 1

    init(_ bytes: ArraySlice<UInt8>) {
        self.bytes = bytes
        index = bytes.startIndex
    }

    /// The next token and the line it starts on; `nil` at the end of the text.
    mutating func next() throws(ResourceError) -> (token: Token, line: Int)? {
        try skipTrivia()
        guard index < bytes.endIndex else { return nil }
        let start = line
        let byte = bytes[index]
        switch byte {
        case UInt8(ascii: "{"), UInt8(ascii: "}"), UInt8(ascii: "("), UInt8(ascii: ")"), UInt8(ascii: "="),
            UInt8(ascii: ";"), UInt8(ascii: ","):
            index += 1
            return (.punctuation(byte), start)
        case UInt8(ascii: "<"):
            index += 1
            while index < bytes.endIndex, bytes[index] != UInt8(ascii: ">") {
                guard Self.hexValue(bytes[index]) != nil || Self.isWhitespace(bytes[index]) else {
                    throw failure("a character other than a hex digit in data")
                }
                advance()
            }
            guard index < bytes.endIndex else { throw ResourceError(line: start, message: "data the text ends inside") }
            index += 1
            return (.data, start)
        case UInt8(ascii: "\""), UInt8(ascii: "'"):
            return (.string(try quoted()), start)
        case let byte where Self.isUnquoted(byte):
            let first = index
            while index < bytes.endIndex, Self.isUnquoted(bytes[index]) { index += 1 }
            return (.string(String(decoding: bytes[first..<index], as: UTF8.self)), start)
        default:
            throw failure("an unexpected character")
        }
    }

    /// A quoted string, decoded as CoreFoundation decodes it: an escape gives one UTF-16 code unit, so a pair of
    /// `\U` escapes can spell a surrogate pair.
    private mutating func quoted() throws(ResourceError) -> String {
        let quote = bytes[index]
        let start = line
        index += 1
        var units: [UInt16] = []
        var literal = index
        func flush(upTo end: Int) {
            units.append(contentsOf: String(decoding: bytes[literal..<end], as: UTF8.self).utf16)
        }
        while true {
            guard index < bytes.endIndex else {
                throw ResourceError(line: start, message: "a quoted string the text ends inside")
            }
            let byte = bytes[index]
            if byte == quote {
                flush(upTo: index)
                index += 1
                return String(decoding: units, as: UTF16.self)
            }
            guard byte == UInt8(ascii: "\\"), index + 1 < bytes.endIndex else {
                advance()
                continue
            }
            flush(upTo: index)
            index += 1
            let escaped = bytes[index]
            advance()
            switch escaped {
            case UInt8(ascii: "0")...UInt8(ascii: "7"):
                var value = escaped - UInt8(ascii: "0")
                for _ in 0..<2 {
                    guard index < bytes.endIndex, (UInt8(ascii: "0")...UInt8(ascii: "7")).contains(bytes[index]) else {
                        break
                    }
                    value = value &<< 3 &+ (bytes[index] - UInt8(ascii: "0"))
                    index += 1
                }
                // CoreFoundation decodes the byte as NeXTSTEP Latin, which is ASCII below 128; this reader decodes a
                // byte above that as the replacement character.
                units.append(value < 0x80 ? UInt16(value) : 0xFFFD)
            case UInt8(ascii: "U"):
                var value: UInt16 = 0
                for _ in 0..<4 {
                    guard index < bytes.endIndex, let digit = Self.hexValue(bytes[index]) else { break }
                    value = value << 4 + UInt16(digit)
                    index += 1
                }
                units.append(value)
            case UInt8(ascii: "a"): units.append(0x07)
            case UInt8(ascii: "b"): units.append(0x08)
            case UInt8(ascii: "f"): units.append(0x0C)
            case UInt8(ascii: "n"): units.append(0x0A)
            case UInt8(ascii: "r"): units.append(0x0D)
            case UInt8(ascii: "t"): units.append(0x09)
            case UInt8(ascii: "v"): units.append(0x0B)
            default: units.append(UInt16(escaped))
            }
            literal = index
        }
    }

    private mutating func skipTrivia() throws(ResourceError) {
        while index < bytes.endIndex {
            if Self.isWhitespace(bytes[index]) {
                advance()
            } else if bytes[index...].starts(with: [UInt8(ascii: "/"), UInt8(ascii: "/")]) {
                while index < bytes.endIndex, bytes[index] != 0x0A, bytes[index] != 0x0D { index += 1 }
            } else if bytes[index...].starts(with: [UInt8(ascii: "/"), UInt8(ascii: "*")]) {
                let start = line
                index += 2
                while !bytes[index...].starts(with: [UInt8(ascii: "*"), UInt8(ascii: "/")]) {
                    guard index < bytes.endIndex else {
                        throw ResourceError(line: start, message: "a comment the text ends inside")
                    }
                    advance()
                }
                index += 2
            } else {
                return
            }
        }
    }

    private mutating func advance() {
        let byte = bytes[index]
        index += 1
        if byte == 0x0A || (byte == 0x0D && (index == bytes.endIndex || bytes[index] != 0x0A)) { line += 1 }
    }

    private func failure(_ message: String) -> ResourceError { ResourceError(line: line, message: message) }

    private static func isWhitespace(_ byte: UInt8) -> Bool {
        byte == 0x20 || (0x09...0x0D).contains(byte)
    }

    /// The characters CoreFoundation's old-style reader takes in an unquoted string.
    private static func isUnquoted(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
            UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "_"), UInt8(ascii: "$"), UInt8(ascii: "/"),
            UInt8(ascii: ":"), UInt8(ascii: "."), UInt8(ascii: "-"):
            true
        default:
            false
        }
    }

    private static func hexValue(_ byte: UInt8) -> UInt8? {
        switch byte {
        case UInt8(ascii: "0")...UInt8(ascii: "9"): byte - UInt8(ascii: "0")
        case UInt8(ascii: "a")...UInt8(ascii: "f"): byte - UInt8(ascii: "a") + 10
        case UInt8(ascii: "A")...UInt8(ascii: "F"): byte - UInt8(ascii: "A") + 10
        default: nil
        }
    }
}
