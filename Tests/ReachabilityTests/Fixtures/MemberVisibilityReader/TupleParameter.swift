import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads the element of a parameter of a tuple type
func tupleParameterCount(_ pair: (count: Int, name: String), _ changed: inout (count: Int, name: String)) -> Int {
    changed.count = pair.count
    return changed.count
}
