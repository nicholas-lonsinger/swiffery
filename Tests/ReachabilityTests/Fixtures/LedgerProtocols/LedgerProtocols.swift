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

public protocol Holding {
    associatedtype Held
}

public struct Pocket<Item: Holding> where Item.Held: Labeled {}

public struct Tray<Item> {}

@propertyWrapper
public struct Marked<Mark: Labeled> {
    public var wrappedValue: Int

    public init(wrappedValue: Int) {
        self.wrappedValue = wrappedValue
    }
}

public func firstItem<Items: Sequence>(of items: Items) -> Items.Element? {
    items.first { _ in true }
}

public func useLabeledType<Item: Labeled>(_ type: Item.Type) {}

public protocol Gathering {
    // swiffery:ignore - a conformance's typealias witnesses it
    associatedtype Gathered: Sequence where Gathered.Element: Sequence
}
