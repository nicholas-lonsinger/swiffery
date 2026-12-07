// The tuples whose elements the files `Tuple*.swift` read, each of which imports a module it does not need.
typealias Pair = (count: Int, name: String)

let storedPair: (count: Int, name: String) = (1, "a")

let pairs: [(count: Int, name: String)] = [(1, "a")]

struct PairHolder {
    let pair: (count: Int, name: String) = (1, "a")

    func makePair() -> (count: Int, name: String) {
        pair
    }
}

func makePair() -> (count: Int, name: String) {
    (1, "a")
}

func maybePair() -> (count: Int, name: String)? {
    nil
}

func nestedPair() -> (inner: (count: Int, name: String), extra: Int) {
    ((1, "a"), 2)
}
