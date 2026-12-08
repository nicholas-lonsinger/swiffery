import Almanac
import Catalog

// The store records nothing at `rawValue`, and the code does not write the type of the closure's parameter.
// swiffery:ignore - reads a member the compiler synthesizes on a closure's shorthand parameter
private func seasonNames() -> [String] {
    seasons.map { $0.rawValue } // expect: unjudged member 'rawValue' of a value whose type is not written, until the type is written
}
