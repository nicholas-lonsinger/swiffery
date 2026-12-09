// The file names a tuple's element, which the store records nothing at: the directive takes the import out of those
// undecided, so it changes the report.
import Catalog // swiffery:ignore - kept for the tuple's element

// swiffery:ignore - names a tuple's element
func acknowledgedCounts() -> [Int] {
    [(name: "a", count: 1)].map { $0.count }
}
