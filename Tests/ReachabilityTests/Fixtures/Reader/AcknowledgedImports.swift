// The file names a tuple's element, which the store records nothing at: each directive takes its own import out of
// those undecided.
import Catalog // swiffery:ignore - kept for the tuple's element
import CatalogExtras // swiffery:ignore - kept for the tuple's element

// swiffery:ignore - names a tuple's element
func acknowledgedPairCounts() -> [Int] {
    [(name: "a", count: 1)].map { $0.count }
}
