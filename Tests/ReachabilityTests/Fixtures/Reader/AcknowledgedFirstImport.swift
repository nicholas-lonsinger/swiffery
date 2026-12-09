// The file names a tuple's element, which the store records nothing at: the directive takes its own import out of
// those undecided, and leaves the other there.
import Catalog // swiffery:ignore - kept for the tuple's element
import CatalogExtras // expect: undecided-import import of 'CatalogExtras'

// swiffery:ignore - names a tuple's element
func acknowledgedFirstCounts() -> [Int] {
    [(name: "a", count: 1)].map { $0.count }
}
