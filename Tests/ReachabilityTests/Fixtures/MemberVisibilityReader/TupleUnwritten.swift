import Catalog // expect: undecided-import import of 'Catalog'

// swiffery:ignore - reads the element of a tuple whose type the code does not write
func shorthandCounts() -> [Int] {
    pairs.map { $0.count }
}
