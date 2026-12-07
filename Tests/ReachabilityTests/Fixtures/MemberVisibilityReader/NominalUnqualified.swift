import Almanac
import AlmanacExtras
import Catalog // expect: unused-import import of 'Catalog'

// With MemberImportVisibility, the `hashValue` the compiler synthesizes for the conformance `AlmanacExtras` declares
// needs `AlmanacExtras`, which the file names nothing else of.
extension Mark {
    // swiffery:ignore - reads a member the compiler synthesizes on implicit `self`
    func bareHash() -> Int {
        hashValue
    }
}
