import Catalog

// swiffery:ignore - reads the element of a tuple whose type the code does not write
func shorthandCounts() -> [Int] {
    pairs.map { $0.count } // expect: unjudged member 'count' of a value whose type is not written, until the type is written
}
