import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads the element of a tuple element
func nestedCount() -> Int {
    nestedPair().inner.count
}
