import Almanac
import AlmanacExtras
import Catalog

// `rawValue` is `Almanac`'s `Season`'s, which `Lens`'s `@dynamicMemberLookup` subscript reaches; the store records the
// subscript at the `.` and nothing at `rawValue`.
// swiffery:ignore - reads a member the compiler synthesizes through a dynamic member subscript
func lensRawValue() -> Lens<String> {
    seasonLens().rawValue // expect: unjudged member 'rawValue' reached through a dynamic member subscript
}
