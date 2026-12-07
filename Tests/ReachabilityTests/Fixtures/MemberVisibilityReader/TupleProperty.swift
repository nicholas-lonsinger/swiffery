import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads the elements of variables of a tuple type
func propertyCount() -> Int {
    storedPair.count + PairHolder().pair.count
}

extension PairHolder {
    // swiffery:ignore - reads the element of its own property of a tuple type
    func ownCount() -> Int {
        pair.count
    }
}
