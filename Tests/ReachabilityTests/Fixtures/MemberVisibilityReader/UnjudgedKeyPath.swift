import Almanac
import Catalog

// In a key path the store records no dynamic member subscript, so a written root shows no more than none does.
// swiffery:ignore - names members the compiler synthesizes in key paths
func seasonNamePaths() -> [String] {
    let rooted = \Season.rawValue // expect: unjudged member 'rawValue' in a key path, where a dynamic member subscript may reach it
    return seasons.map { $0[keyPath: rooted] } + seasons.map(\.rawValue) // expect: unjudged member 'rawValue' in a key path, where a dynamic member subscript may reach it
}
