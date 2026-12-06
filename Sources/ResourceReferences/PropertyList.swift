import Foundation

extension ClassReference {
    /// The strings at `InfoPlistKey.classNaming`'s paths in a property list, XML, binary or old-style; none in a
    /// property list whose root is not a dictionary.
    static func inPropertyList(_ contents: Data) throws(ResourceError) -> [ClassReference] {
        var matcher = KeyPathMatcher()
        if contents.starts(with: Array("bplist".utf8)) {
            try readBinary(contents, into: &matcher)
        } else if let text = utf8Text(contents),
            let first = text.first(where: { !($0 == 0x20 || (0x09...0x0D).contains($0)) }), first != UInt8(ascii: "<")
        {
            try readOldStyle(text, into: &matcher)
        } else {
            let reader = XMLPropertyList()
            try parseMarkup(contents, into: reader)
            matcher = reader.matcher
        }
        return matcher.references
    }
}

/// The kind of a value in a property list, and a string's contents.
enum PropertyValue {
    case string(String)
    case dictionary
    case array
    /// A number, Boolean, date or data.
    case other
}

/// Finds the strings at `InfoPlistKey.classNaming`'s paths in a property list read as a stream of values in
/// document order, keeping only the containers that are open.
struct KeyPathMatcher {
    private(set) var references: [ClassReference] = []
    private var open: [Container] = []

    private struct Container {
        /// Each path that leads into this container: its index in `classNaming`, and the steps already taken.
        let paths: [(row: Int, taken: Int)]
        /// In a dictionary, the key of the value being read.
        var key: String?
    }

    /// The key of the next value in the innermost open dictionary.
    mutating func key(_ key: String) {
        open[open.count - 1].key = key
    }

    /// A value starts; a dictionary or array stays open until `end()`.
    mutating func value(_ value: PropertyValue, line: Int?) throws(ResourceError) {
        var paths: [(row: Int, taken: Int)] = []
        if let container = open.last {
            let topLevelKey = open.count == 1 ? container.key.map(unqualified) : nil
            for (row, taken) in container.paths {
                let path = InfoPlistKey.classNaming[row].path
                if case .key(let name) = path[taken], name != container.key && name != topLevelKey { continue }
                if taken + 1 == path.count {
                    guard case .string(let written) = value else { throw mismatch("a string", line: line) }
                    if let name = ClassName(written: written) {
                        references.append(
                            ClassReference(name: name, line: line, origin: .propertyList(InfoPlistKey.classNaming[row]))
                        )
                    }
                } else {
                    switch (path[taken + 1], value) {
                    case (.key, .dictionary), (.anyValue, .dictionary), (.anyElement, .array): break
                    case (.anyElement, _): throw mismatch("an array", line: line)
                    default: throw mismatch("a dictionary", line: line)
                    }
                    paths.append((row, taken + 1))
                }
            }
        } else if case .dictionary = value {
            paths = InfoPlistKey.classNaming.indices.map { ($0, 0) }
        }
        switch value {
        case .dictionary, .array: open.append(Container(paths: paths))
        case .string, .other: break
        }
    }

    /// The innermost open dictionary or array ends.
    mutating func end() {
        open.removeLast()
    }

    private func mismatch(_ expected: String, line: Int?) -> ResourceError {
        let path = open.map { $0.key ?? "[]" }.joined(separator: " › ")
        return ResourceError(line: line, message: "\(path) is not \(expected)")
    }
}

/// A top-level key without the `-platform` and `~device` qualifiers Info.plist allows on it.
private func unqualified(_ key: String) -> String {
    var key = key[...]
    if let tilde = key.lastIndex(of: "~"), devices.contains(key[key.index(after: tilde)...]) {
        key = key[..<tilde]
    }
    if let hyphen = key.lastIndex(of: "-"), platforms.contains(key[key.index(after: hyphen)...]) {
        key = key[..<hyphen]
    }
    return String(key)
}

private let platforms: Set<Substring> = [
    "freebsd", "hpux", "iphoneos", "linux", "macos", "solaris", "tvos", "visionos", "watchos", "windows",
]
private let devices: Set<Substring> = ["appletv", "applevision", "applewatch", "iphone", "ipad", "mac"]

/// Reads a binary property list. The value CoreFoundation builds is a tree whose depth CoreFoundation bounds; the walk
/// over it keeps its own stack.
private func readBinary(_ contents: Data, into matcher: inout KeyPathMatcher) throws(ResourceError) {
    let root: Any
    do {
        root = try PropertyListSerialization.propertyList(from: contents, format: nil)
    } catch {
        throw ResourceError(line: nil, message: "the file is not a well-formed binary property list")
    }
    /// Gives `object` to the matcher, and returns its entries if it is a dictionary or array.
    func read(_ object: Any) throws(ResourceError) -> [(key: String?, value: Any)]? {
        if let string = object as? String {
            try matcher.value(.string(string), line: nil)
        } else if let dictionary = object as? [String: Any] {
            try matcher.value(.dictionary, line: nil)
            return dictionary.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
        } else if let array = object as? [Any] {
            try matcher.value(.array, line: nil)
            return array.map { (nil, $0) }
        } else {
            try matcher.value(.other, line: nil)
        }
        return nil
    }
    var open: [IndexingIterator<[(key: String?, value: Any)]>] = []
    if let entries = try read(root) { open.append(entries.makeIterator()) }
    while !open.isEmpty {
        guard let (key, value) = open[open.count - 1].next() else {
            open.removeLast()
            matcher.end()
            continue
        }
        if let key { matcher.key(key) }
        if let entries = try read(value) { open.append(entries.makeIterator()) }
    }
}

/// Reads an old-style property list, checking its grammar.
private func readOldStyle(_ text: ArraySlice<UInt8>, into matcher: inout KeyPathMatcher) throws(ResourceError) {
    enum Expecting { case value, keyOrEnd, equals, semicolon, elementOrEnd, commaOrEnd, endOfText }
    var tokens = OpenStepTokens(text)
    var open: [Bool] = []  // Whether each open container is a dictionary.
    var expecting = Expecting.value
    func afterValue() -> Expecting {
        guard let isDictionary = open.last else { return .endOfText }
        return isDictionary ? .semicolon : .commaOrEnd
    }
    func unexpected(_ expecting: Expecting) -> String {
        switch expecting {
        case .value, .elementOrEnd: "a token where a value belongs"
        case .keyOrEnd: "a token where a key belongs"
        case .equals: "expected '=' after a key"
        case .semicolon: "expected ';' after a value"
        case .commaOrEnd: "expected ',' or ')' after an element"
        case .endOfText: "text after the property list's value"
        }
    }
    while true {
        let next = try tokens.next()
        guard let (token, line) = next else {
            guard expecting == .endOfText else {
                throw ResourceError(line: tokens.line, message: "the text ends inside the property list")
            }
            return
        }
        switch (expecting, token) {
        case (.keyOrEnd, .punctuation(UInt8(ascii: "}"))), (.elementOrEnd, .punctuation(UInt8(ascii: ")"))),
            (.commaOrEnd, .punctuation(UInt8(ascii: ")"))):
            open.removeLast()
            matcher.end()
            expecting = afterValue()
        case (.keyOrEnd, .string(let key)):
            matcher.key(key)
            expecting = .equals
        case (.equals, .punctuation(UInt8(ascii: "="))):
            expecting = .value
        case (.semicolon, .punctuation(UInt8(ascii: ";"))):
            expecting = .keyOrEnd
        case (.commaOrEnd, .punctuation(UInt8(ascii: ","))):
            expecting = .elementOrEnd
        case (.value, .punctuation(UInt8(ascii: "{"))), (.elementOrEnd, .punctuation(UInt8(ascii: "{"))):
            try matcher.value(.dictionary, line: line)
            open.append(true)
            expecting = .keyOrEnd
        case (.value, .punctuation(UInt8(ascii: "("))), (.elementOrEnd, .punctuation(UInt8(ascii: "("))):
            try matcher.value(.array, line: line)
            open.append(false)
            expecting = .elementOrEnd
        case (.value, .string(let string)), (.elementOrEnd, .string(let string)):
            try matcher.value(.string(string), line: line)
            expecting = afterValue()
        case (.value, .data), (.elementOrEnd, .data):
            try matcher.value(.other, line: line)
            expecting = afterValue()
        default:
            throw ResourceError(line: line, message: unexpected(expecting))
        }
    }
}

/// Reads an XML property list's elements into a matcher, checking the structure the format requires.
private final class XMLPropertyList: MarkupHandler {
    private(set) var matcher = KeyPathMatcher()
    private var open: [Element] = []
    private var text = ""

    private enum Element {
        case plist(holdsValue: Bool)
        case dictionary(expectingKey: Bool)
        case array
        /// A `<key>` or `<string>`, whose text is collected, with the line its start tag ends on.
        case text(isKey: Bool, line: Int)
        case scalar
    }

    func start(_ name: String, attributes: [String: String], line: Int) throws(ResourceError) {
        guard let parent = open.last else {
            guard name == "plist" else { throw ResourceError(line: line, message: "the root element is not <plist>") }
            open.append(.plist(holdsValue: false))
            return
        }
        switch parent {
        case .text, .scalar:
            throw ResourceError(line: line, message: "<\(name)> inside a property list value that holds only text")
        case .plist(holdsValue: true):
            throw ResourceError(line: line, message: "a second value in <plist>")
        case .dictionary(expectingKey: true):
            guard name == "key" else { throw ResourceError(line: line, message: "<\(name)> where a <dict> needs a <key>") }
            open.append(.text(isKey: true, line: line))
        case .plist(holdsValue: false), .dictionary(expectingKey: false), .array:
            switch name {
            case "dict":
                try matcher.value(.dictionary, line: line)
                open.append(.dictionary(expectingKey: true))
            case "array":
                try matcher.value(.array, line: line)
                open.append(.array)
            case "string":
                open.append(.text(isKey: false, line: line))
            case "integer", "real", "true", "false", "date", "data":
                try matcher.value(.other, line: line)
                open.append(.scalar)
            default:
                throw ResourceError(line: line, message: "<\(name)> is not a property list value")
            }
            switch parent {
            case .plist: open[open.count - 2] = .plist(holdsValue: true)
            case .dictionary: open[open.count - 2] = .dictionary(expectingKey: true)
            default: break
            }
        }
        text = ""
    }

    func end(line: Int) throws(ResourceError) {
        switch open.removeLast() {
        case .plist(holdsValue: false):
            throw ResourceError(line: line, message: "a <plist> that holds no value")
        case .dictionary(expectingKey: false):
            throw ResourceError(line: line, message: "a <dict> whose last <key> has no value")
        case .dictionary, .array:
            matcher.end()
        case .text(isKey: true, _):
            matcher.key(text)
            open[open.count - 1] = .dictionary(expectingKey: false)
        case .text(isKey: false, let start):
            try matcher.value(.string(text), line: start)
        case .plist, .scalar:
            break
        }
    }

    func text(_ text: String) {
        if case .text = open.last { self.text += text }
    }
}
