import Almanac
import AlmanacExtras
import Catalog

// In a key path the store records no dynamic member subscript, and nothing at `rawValue`, `Almanac`'s.
// swiffery:ignore - names a member the compiler synthesizes through a dynamic member subscript in a key path
func lensRawValuePath() -> AnyKeyPath {
    \SeasonLens.rawValue // expect: unjudged member 'rawValue' in a key path, where a dynamic member subscript may reach it
}
