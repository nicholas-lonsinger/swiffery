import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads the element of a tuple through a key path
func keyPathCounts() -> [Int] {
    pairs.map(\(count: Int, name: String).count)
}
