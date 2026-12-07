import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads the element of a closure parameter of a tuple type
func closureCounts() -> [Int] {
    pairs.map { (pair: (count: Int, name: String)) in pair.count }
}
