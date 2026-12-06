import Foundation

extension ClassReference {
    /// Every assignment in an `.xcconfig` to a build setting that writes a class-naming Info.plist key.
    ///
    /// The grammar is swift-build's `MacroConfigFileParser`, which Xcode builds with. An `#include` is not followed.
    static func inBuildConfiguration(_ contents: Data) throws(ResourceError) -> [ClassReference] {
        guard let text = utf8Text(contents) else { throw ResourceError(line: nil, message: "not UTF-8 text") }
        var reader = BuildConfigurationReader(text)
        var references: [ClassReference] = []
        while let assignment = try reader.next() {
            if let key = infoPlistKeys[assignment.name[...]], let name = ClassName(written: assignment.value) {
                references.append(ClassReference(name: name, line: assignment.line, origin: .buildSetting(key)))
            }
        }
        return references
    }

    /// Every `setting = value;` in an Xcode project for a build setting that writes a class-naming Info.plist key.
    ///
    /// Every such assignment counts wherever it is written, which in a project Xcode wrote is a `buildSettings`
    /// dictionary, so the project is read as a sequence of tokens and its nesting is not read.
    static func inXcodeProject(_ contents: Data) throws(ResourceError) -> [ClassReference] {
        guard let text = utf8Text(contents) else { throw ResourceError(line: nil, message: "not UTF-8 text") }
        var tokens = OpenStepTokens(text)
        var references: [ClassReference] = []
        while let (token, _) = try tokens.next() {
            guard case .string(let setting) = token, let (name, rest) = settingName(prefixing: setting[...]),
                rest.isEmpty, let key = infoPlistKeys[name], try tokens.next()?.token == .punctuation(UInt8(ascii: "="))
            else { continue }
            guard let (value, line) = try tokens.next() else {
                throw ResourceError(line: tokens.line, message: "the text ends where the value of \(setting) belongs")
            }
            guard case .string(let written) = value else {
                throw ResourceError(line: line, message: "the value of \(setting) is not a string")
            }
            let after = try tokens.next()
            guard after?.token == .punctuation(UInt8(ascii: ";")) else {
                throw ResourceError(line: after?.line ?? tokens.line, message: "expected ';' after the value of \(setting)")
            }
            if let name = ClassName(written: written) {
                references.append(ClassReference(name: name, line: line, origin: .buildSetting(key)))
            }
        }
        return references
    }
}

private let infoPlistKeys: [Substring: InfoPlistKey] = Dictionary(
    uniqueKeysWithValues: InfoPlistKey.fromBuildSettings.map { (Substring("INFOPLIST_KEY_\($0)"), $0) })

/// The name of the build setting `written` starts with, past any `[condition=value]` suffixes, and the text after
/// them; `nil` if it starts with no setting name.
private func settingName(prefixing written: Substring) -> (name: Substring, rest: Substring)? {
    let name = written.prefix { $0 == "_" || ($0.isASCII && ($0.isLetter || $0.isNumber)) }
    guard let first = name.first, !first.isNumber else { return nil }
    var rest = written[name.endIndex...]
    while rest.first == "[" {
        guard let close = rest.firstIndex(of: "]") else { return nil }
        rest = rest[rest.index(after: close)...]
    }
    return (name, rest)
}

/// The assignments of an `.xcconfig`, read by the grammar of swift-build's `MacroConfigFileParser`: a line ends at
/// `\n`, `\r`, `\r\n`, U+2028 or U+2029; `//` starts a comment anywhere; a value loses its trailing whitespace, then
/// one `;` and the whitespace before it; and a value ending in `\` continues on the next line, the two parts joined
/// by a space.
private struct BuildConfigurationReader {
    private let bytes: ArraySlice<UInt8>
    private var index: Int
    private var line = 1

    init(_ bytes: ArraySlice<UInt8>) {
        self.bytes = bytes
        index = bytes.startIndex
    }

    /// The next assignment, with the line its `=` is on; `nil` at the end of the text.
    mutating func next() throws(ResourceError) -> (name: String, value: String, line: Int)? {
        while index < bytes.endIndex {
            skipSpaceAndComment()
            if atEndOfLine {
                skipEndOfLine()
            } else if bytes[index] == UInt8(ascii: "#") {
                try directive()
                skipEndOfLine()
            } else {
                let assignment = try self.assignment()
                skipEndOfLine()
                return assignment
            }
        }
        return nil
    }

    /// Checks an `#include "file"` or `#include? "file"` line.
    private mutating func directive() throws(ResourceError) {
        index += 1
        skipSpaceAndComment()
        let keyword = index
        skip { $0 == 0x20 || (0x09...0x0D).contains($0) }
        guard ["include", "include?"].contains(String(decoding: bytes[keyword..<index], as: UTF8.self)) else {
            throw failure("a directive other than #include")
        }
        skipSpaceAndComment()
        guard !atEndOfLine, bytes[index] == UInt8(ascii: "\"") else { throw failure("an #include without a quoted path") }
        index += 1
        skip { $0 == UInt8(ascii: "\"") }
        guard !atEndOfLine else { throw failure("an #include whose path has no closing quote") }
        index += 1
        skipSpaceAndComment()
        guard atEndOfLine else { throw failure("text after an #include's path") }
    }

    private mutating func assignment() throws(ResourceError) -> (name: String, value: String, line: Int) {
        let start = index
        guard Self.isNameCharacter(bytes[index]), !(UInt8(ascii: "0")...UInt8(ascii: "9")).contains(bytes[index]) else {
            throw failure("not a build setting assignment")
        }
        while index < bytes.endIndex, Self.isNameCharacter(bytes[index]) { index += 1 }
        let name = String(decoding: bytes[start..<index], as: UTF8.self)
        skipSpaceAndComment()
        while !atEndOfLine, bytes[index] == UInt8(ascii: "[") {
            skip { $0 == UInt8(ascii: "=") || $0 == UInt8(ascii: "]") }
            guard !atEndOfLine, bytes[index] == UInt8(ascii: "=") else { throw failure("a condition without '='") }
            skip { $0 == UInt8(ascii: "]") }
            guard !atEndOfLine else { throw failure("a condition without ']'") }
            index += 1
            skipSpaceAndComment()
        }
        guard !atEndOfLine, bytes[index] == UInt8(ascii: "=") else { throw failure("not a build setting assignment") }
        index += 1
        let line = self.line
        var parts: [String] = []
        while let part = valuePart() {
            guard part.last == UInt8(ascii: "\\") else {
                parts.append(String(decoding: part, as: UTF8.self))
                break
            }
            let continued = String(decoding: part.dropLast(), as: UTF8.self).trimmingCharacters(in: .whitespaces)
            if !continued.isEmpty { parts.append(continued) }
            skipEndOfLine()
        }
        return (name, parts.joined(separator: " "), line)
    }

    /// The value written on the rest of the line, trimmed; `nil` if there is none.
    private mutating func valuePart() -> ArraySlice<UInt8>? {
        skipSpaceAndComment()
        guard !atEndOfLine else { return nil }
        let start = index
        while !atEndOfLine, !atComment { index += 1 }
        var end = index
        skipSpaceAndComment()
        func trimSpace() {
            while end > start, Self.isSpace(bytes[end - 1]) { end -= 1 }
        }
        trimSpace()
        if bytes[end - 1] == UInt8(ascii: ";") {
            end -= 1
            trimSpace()
        }
        return bytes[start..<end]
    }

    /// Moves to the end of the line, or to the first byte `stop` accepts before it.
    private mutating func skip(until stop: (UInt8) -> Bool) {
        while !atEndOfLine, !stop(bytes[index]) { index += 1 }
    }

    private mutating func skipSpaceAndComment() {
        while index < bytes.endIndex {
            if Self.isSpace(bytes[index]) {
                index += 1
            } else if atComment {
                while !atEndOfLine { index += 1 }
            } else {
                return
            }
        }
    }

    /// Moves past the end of the line `atEndOfLine` is at, if it is not the end of the text.
    private mutating func skipEndOfLine() {
        guard index < bytes.endIndex else { return }
        switch bytes[index] {
        case 0x0D: index += bytes[index...].starts(with: [0x0D, 0x0A]) ? 2 : 1
        case 0xE2: index += 3
        default: index += 1
        }
        line += 1
    }

    private var atEndOfLine: Bool {
        let rest = bytes[index...]
        return rest.isEmpty || rest.first == 0x0A || rest.first == 0x0D || rest.starts(with: [0xE2, 0x80, 0xA8])
            || rest.starts(with: [0xE2, 0x80, 0xA9])
    }

    private var atComment: Bool { bytes[index...].starts(with: [UInt8(ascii: "/"), UInt8(ascii: "/")]) }

    private func failure(_ message: String) -> ResourceError { ResourceError(line: line, message: message) }

    private static func isSpace(_ byte: UInt8) -> Bool { byte == 0x20 || byte == 0x09 || byte == 0x0B || byte == 0x0C }

    private static func isNameCharacter(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
            UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "_"):
            true
        default:
            false
        }
    }
}
