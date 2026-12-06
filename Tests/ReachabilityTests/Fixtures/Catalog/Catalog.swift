public struct Book {
    public init() {}
}

public func makeBook() -> Book {
    Book()
}

public func takesBook(_: Book) {}

public protocol Titled {
    var title: String { get }
}

public func title(of titled: some Titled) -> String {
    titled.title
}

public protocol Describing {
    func describe() -> String
}

/// A program's entry point, whose `main()` an extension in another module provides.
public protocol Entry {
    init()
}

public enum Genre: String {
    case novel
}

open class Shelf {
    public init() {}

    open func arrange() {}
}

/// Not `Sendable`, in a module built in the Swift 5 language mode.
public final class Ledger {
    public init() {}
}

func catalogSize() -> Int {
    0
}
