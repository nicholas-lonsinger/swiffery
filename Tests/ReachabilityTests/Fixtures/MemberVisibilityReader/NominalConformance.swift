import AlmanacExtras
import Catalog // expect: unused-import import of 'Catalog'

// With MemberImportVisibility, the `hashValue` the compiler synthesizes for the conformance `AlmanacExtras` declares
// needs `AlmanacExtras`, which the file names nothing else of.
// swiffery:ignore - reads a member the compiler synthesizes for a conformance another module declares
func markHash() -> Int {
    makeMark().hashValue
}
