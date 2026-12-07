import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads the element of a local of a tuple type
func typedLocalCount() -> Int {
    let pair: (count: Int, name: String) = (1, "a")
    return pair.count
}
