import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads the element of a tuple a typealias names
func aliasCount(_ pair: Pair) -> Int {
    pair.count
}
