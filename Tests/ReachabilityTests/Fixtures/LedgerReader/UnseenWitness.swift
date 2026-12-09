import Dependency
import LedgerOutliers

// `Described` requires its base's element's `Element`, `Character` by a conformance of `String`'s the scan does not
// read, to be `Describing`, which `LedgerOutliers` declares.
// swiffery:ignore - uses a conformance of a type witness in an inlined body
@inlinable public func describeStrings() {
    _ = Described<[String]>.self
}
