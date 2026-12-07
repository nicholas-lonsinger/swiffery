import Catalog // expect: unused-import import of 'Catalog'

func throwingPair() throws -> (count: Int, name: String) {
    (1, "a")
}

func asyncPair() async -> (count: Int, name: String) {
    (1, "a")
}

// swiffery:ignore - reads the elements of tuples the code tries, awaits and unwraps
func wrappedCounts() async throws -> Int {
    let thrown = try throwingPair()
    let awaited = await asyncPair()
    return thrown.count + awaited.count + maybePair()!.count
}
