import Foundation

/// A pattern over root-relative paths, whose components are joined by `/`.
///
/// `*` matches any characters within one component, `**` any characters across components, and `?` one character
/// other than `/`; `**/` also matches no directory at all. A pattern that matches a directory matches every file under
/// it.
public struct Glob: Sendable {
    private let pattern: [Character]

    /// A pattern relative to the root of `tree`, or an absolute path under it; `.` components and a trailing separator
    /// change nothing.
    ///
    /// - Throws: `ScanError` when an absolute pattern is not under the root.
    public init(_ pattern: String, in tree: SourceTree) throws {
        let components: [String]
        if NSString(string: pattern).isAbsolutePath {
            // Only the part before the first wildcard is a path the file system can resolve.
            let wildcard = pattern.firstIndex { $0 == "*" || $0 == "?" } ?? pattern.endIndex
            let separator = pattern[..<wildcard].lastIndex(where: Self.isSeparator) ?? pattern.startIndex
            // The separator stays in the path when it is the file system's root.
            let literalEnd = separator == pattern.startIndex ? pattern.index(after: separator) : separator
            let literal = wildcard == pattern.endIndex ? pattern[...] : pattern[..<literalEnd]
            guard let relative = tree.relativeComponents(of: String(literal)) else {
                throw ScanError("the pattern \(pattern) is not under the root \(tree.root)")
            }
            components = relative + Self.components(of: pattern[literal.endIndex...])
        } else {
            components = Self.components(of: pattern[...])
        }
        self.init(components)
    }

    /// A pattern relative to a root no tree is at hand for, as the scans' that `swiffery combine` reads; `nil` for an
    /// absolute pattern. `.` components and a trailing separator change nothing.
    public init?(rootRelative pattern: String) {
        guard !NSString(string: pattern).isAbsolutePath else {
            return nil
        }
        self.init(Self.components(of: pattern[...]))
    }

    private init(_ components: [String]) {
        let components = components.filter { $0 != "." }
        pattern = Array(components.isEmpty ? "**" : components.joined(separator: "/"))
    }

    private static func components(of pattern: Substring) -> [String] {
        pattern.split(whereSeparator: isSeparator).map(String.init)
    }

    private static func isSeparator(_ character: Character) -> Bool {
        #if os(Windows)
        character == "/" || character == "\\"
        #else
        character == "/"
        #endif
    }

    public func matches(_ path: String) -> Bool {
        let path = Array(path)
        return Self.match(pattern[...], path[...])
            || path.indices.contains { path[$0] == "/" && Self.match(pattern[...], path[..<$0]) }
    }

    private static func match(_ pattern: ArraySlice<Character>, _ path: ArraySlice<Character>) -> Bool {
        guard let first = pattern.first else {
            return path.isEmpty
        }
        let rest = pattern.dropFirst()
        switch first {
        case "*" where rest.first == "*":
            let afterStars = rest.dropFirst()
            if afterStars.first == "/", match(afterStars.dropFirst(), path) {
                return true
            }
            return (path.startIndex...path.endIndex).contains { match(afterStars, path[$0...]) }
        case "*":
            for end in path.startIndex...path.endIndex {
                if match(rest, path[end...]) {
                    return true
                }
                if end < path.endIndex, path[end] == "/" {
                    return false
                }
            }
            return false
        case "?":
            guard let character = path.first, character != "/" else {
                return false
            }
            return match(rest, path.dropFirst())
        default:
            return path.first == first && match(rest, path.dropFirst())
        }
    }
}
