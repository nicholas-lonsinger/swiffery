// A protocol other modules declare conformances to, and what requires them.

public protocol Labeled {}

public func useLabeled<Item: Labeled>(_ item: Item) {}

public struct Shelf<Item: Labeled> {
    public init() {}
}

public struct Crate<Item> {}

open class Bin<Item: Labeled> {
    public init() {}
}
