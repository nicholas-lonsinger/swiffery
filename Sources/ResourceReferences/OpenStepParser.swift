/// Reads an old-style (OpenStep) property list, the format of `project.pbxproj`, keeping each value's line.
struct OpenStepParser {
    private let bytes: [UInt8]
    private var index = 0
    private var line = 1

    init(_ text: String) {
        bytes = Array(text.utf8)
    }

    /// The one value the text holds.
    mutating func document() throws(ResourceError) -> PropertyNode {
        let root = try value()
        try skipTrivia()
        guard index == bytes.count else { throw failure("text after the property list's value") }
        return root
    }

    private mutating func value() throws(ResourceError) -> PropertyNode {
        try skipTrivia()
        let start = line
        guard index < bytes.count else { throw failure("the text ends where a value belongs") }
        switch bytes[index] {
        case UInt8(ascii: "{"):
            index += 1
            var entries: [(key: String, node: PropertyNode)] = []
            while try !consume(UInt8(ascii: "}")) {
                let key = try value()
                guard case .string(let name) = key.value else { throw failure("a \(key.typeName) where a key belongs") }
                try expect(UInt8(ascii: "="))
                entries.append((name, try value()))
                try expect(UInt8(ascii: ";"))
            }
            return PropertyNode(value: .dictionary(entries), line: start)
        case UInt8(ascii: "("):
            index += 1
            var items: [PropertyNode] = []
            while try !consume(UInt8(ascii: ")")) {
                items.append(try value())
                if try !consume(UInt8(ascii: ",")) {
                    try expect(UInt8(ascii: ")"))
                    break
                }
            }
            return PropertyNode(value: .array(items), line: start)
        case UInt8(ascii: "<"):
            index += 1
            while index < bytes.count, bytes[index] != UInt8(ascii: ">") {
                guard Self.isHexDigit(bytes[index]) || bytes[index] == 0x20 || isNewline(bytes[index]) else {
                    throw failure("a character other than a hex digit in data")
                }
                advance()
            }
            try expect(UInt8(ascii: ">"))
            return PropertyNode(value: .other("data"), line: start)
        case UInt8(ascii: "\""), UInt8(ascii: "'"):
            return PropertyNode(value: .string(try quoted()), line: start)
        case let byte where Self.isUnquoted(byte):
            let first = index
            while index < bytes.count, Self.isUnquoted(bytes[index]) { index += 1 }
            return PropertyNode(value: .string(String(decoding: bytes[first..<index], as: UTF8.self)), line: start)
        default:
            throw failure("an unexpected character where a value belongs")
        }
    }

    private mutating func quoted() throws(ResourceError) -> String {
        let quote = bytes[index]
        let start = line
        index += 1
        var text: [UInt8] = []
        while true {
            guard index < bytes.count else {
                throw ResourceError(line: start, message: "a quoted string the text ends inside")
            }
            let byte = bytes[index]
            advance()
            if byte == quote { return String(decoding: text, as: UTF8.self) }
            guard byte == UInt8(ascii: "\\"), index < bytes.count else {
                text.append(byte)
                continue
            }
            let escaped = bytes[index]
            advance()
            switch escaped {
            case UInt8(ascii: "n"): text.append(0x0A)
            case UInt8(ascii: "t"): text.append(0x09)
            case UInt8(ascii: "r"): text.append(0x0D)
            case UInt8(ascii: "a"): text.append(0x07)
            case UInt8(ascii: "b"): text.append(0x08)
            case UInt8(ascii: "f"): text.append(0x0C)
            case UInt8(ascii: "v"): text.append(0x0B)
            case UInt8(ascii: "U"):
                var scalar: UInt32 = 0
                var digits = 0
                while digits < 4, index < bytes.count, let digit = Self.hexValue(bytes[index]) {
                    scalar = scalar * 16 + digit
                    index += 1
                    digits += 1
                }
                guard digits > 0, let character = Unicode.Scalar(scalar) else {
                    throw failure("a \\U escape without a character's hex digits")
                }
                text.append(contentsOf: Array(String(Character(character)).utf8))
            default: text.append(escaped)
            }
        }
    }

    /// Whether the next byte after trivia is `byte`, taking it if so.
    private mutating func consume(_ byte: UInt8) throws(ResourceError) -> Bool {
        try skipTrivia()
        guard index < bytes.count else { throw failure("the text ends inside a dictionary or array") }
        guard bytes[index] == byte else { return false }
        index += 1
        return true
    }

    private mutating func expect(_ byte: UInt8) throws(ResourceError) {
        guard try consume(byte) else { throw failure("expected '\(Character(Unicode.Scalar(byte)))'") }
    }

    private mutating func skipTrivia() throws(ResourceError) {
        while index < bytes.count {
            if isNewline(bytes[index]) || bytes[index] == 0x20 || bytes[index] == 0x09 {
                advance()
            } else if bytes[index] == UInt8(ascii: "/"), index + 1 < bytes.count, bytes[index + 1] == UInt8(ascii: "/")
            {
                while index < bytes.count, bytes[index] != 0x0A { index += 1 }
            } else if bytes[index] == UInt8(ascii: "/"), index + 1 < bytes.count, bytes[index + 1] == UInt8(ascii: "*")
            {
                let start = line
                index += 2
                while !(bytes[index...].starts(with: [UInt8(ascii: "*"), UInt8(ascii: "/")])) {
                    guard index < bytes.count else {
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
        if bytes[index] == 0x0A { line += 1 }
        index += 1
    }

    private func isNewline(_ byte: UInt8) -> Bool { byte == 0x0A || byte == 0x0D }

    private func failure(_ message: String) -> ResourceError { ResourceError(line: line, message: message) }

    /// The characters an unquoted string may hold, as CoreFoundation's old-style reader takes them.
    private static func isUnquoted(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
            UInt8(ascii: "0")...UInt8(ascii: "9"):
            true
        case UInt8(ascii: "_"), UInt8(ascii: "$"), UInt8(ascii: "+"), UInt8(ascii: "/"), UInt8(ascii: ":"),
            UInt8(ascii: "."), UInt8(ascii: "-"):
            true
        default:
            false
        }
    }

    private static func isHexDigit(_ byte: UInt8) -> Bool { hexValue(byte) != nil }

    private static func hexValue(_ byte: UInt8) -> UInt32? {
        switch byte {
        case UInt8(ascii: "0")...UInt8(ascii: "9"): UInt32(byte - UInt8(ascii: "0"))
        case UInt8(ascii: "a")...UInt8(ascii: "f"): UInt32(byte - UInt8(ascii: "a") + 10)
        case UInt8(ascii: "A")...UInt8(ascii: "F"): UInt32(byte - UInt8(ascii: "A") + 10)
        default: nil
        }
    }
}
