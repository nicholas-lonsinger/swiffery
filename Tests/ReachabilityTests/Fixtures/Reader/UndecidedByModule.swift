// The file names a tuple's element, which the store records nothing at, so its code may need any of its imports. One
// module re-exports a module the scan cannot read and the other declares an operator: the store cannot show that a
// build that compiles without either import behaves the same, so neither is undecided, and a directive on one changes
// nothing.
import CatalogFoundation
import CatalogOperators // swiffery:ignore - kept for code to come // expect: superfluous-ignore

// swiffery:ignore - names a tuple's element
func moduleHeldCounts() -> [Int] {
    [(name: "a", count: 1)].map { $0.count }
}
