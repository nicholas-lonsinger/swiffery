import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads the elements of the tuples functions return
func resultCount() -> Int {
    let pair = makePair()
    return pair.count + makePair().count + PairHolder().makePair().count
}
