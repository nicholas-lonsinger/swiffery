import Catalog
import CatalogNesting
import CatalogOperators

extension Book {
    public func summary() -> String {
        ""
    }

    func internalSummary() -> String {
        ""
    }

    public static func <+> (lhs: Book, rhs: Book) -> Book {
        lhs
    }
}

extension Book: @retroactive ExpressibleByIntegerLiteral {
    public init(integerLiteral value: Int) {
        self.init()
    }
}

extension Describing {
    public func describe() -> String {
        ""
    }
}

extension Entry {
    public static func main() {
        _ = Self()
    }
}

public func favoriteGenre() -> Genre {
    .novel
}

public func takesGenre(_: Genre) {}

public func takesFormat(_: Book.Format) {}

public func ledger() -> Ledger {
    Ledger()
}

extension Optional where Wrapped == Book {
    public init(isbn: String) {
        self = isbn.isEmpty ? nil : Book()
    }
}

extension Optional {
    public init(wrapping value: Wrapped) { // expect: unused initializer 'init(wrapping:)'
        self = value
    }
}
