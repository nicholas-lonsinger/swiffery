import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads the elements of optional tuples
func optionalCount() -> Int {
    if let pair = maybePair() {
        return pair.count
    }
    guard let other = maybePair() else {
        return maybePair()?.count ?? 0
    }
    let maybe = maybePair()
    if let maybe {
        return maybe.count
    }
    return other.count
}
