// The file names a tuple's element, which the store records nothing at, so its code may need any of its imports. One
// module re-exports a module the scan cannot read, one declares an operator and one nests a type in another module's
// type: the store cannot show that a build that compiles without any of the imports behaves the same, so none is
// undecided, and a directive on one changes nothing.
import CatalogFoundation
import CatalogNesting
import CatalogOperators // swiffery:ignore - kept for code to come // expect: superfluous-ignore

// swiffery:ignore - names a tuple's element
func moduleHeldCounts() -> [Int] {
    [(name: "a", count: 1)].map { $0.count }
}
