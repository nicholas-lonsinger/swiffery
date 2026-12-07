import Almanac
import Catalog // expect: unused-import import of 'Catalog'

// With MemberImportVisibility, the `hashValue` the compiler synthesizes for `Almanac`'s generic type needs `Almanac`,
// which the file names nothing else of; its generic argument is the standard library's.
// swiffery:ignore - reads a member the compiler synthesizes for a generic type
func tallyHash() -> Int {
    makeTally().hashValue
}
