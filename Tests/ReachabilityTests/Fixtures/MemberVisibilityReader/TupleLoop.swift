import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads the elements of an array of tuples
func loopCount() -> Int {
    var total = 0
    for pair in pairs {
        total += pair.count
    }
    return total
}
