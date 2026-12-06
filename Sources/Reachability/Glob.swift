/// A pattern over root-relative paths, whose components are joined by `/`.
///
/// `*` matches any characters within one component, `**` any characters across components, and `?` one character
/// other than `/`; `**/` also matches no directory at all. A pattern that matches a directory matches every file under
/// it.
public struct Glob: Sendable {
    private let pattern: [Character]

    public init(_ pattern: String) {
        self.pattern = Array(pattern)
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
