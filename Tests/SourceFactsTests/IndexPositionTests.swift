import Testing

@testable import IndexStoreReader
@testable import SourceFacts

/// Compares positions with those the index store records for a file the `swiffery` test run compiles with the
/// first `swiftc` on `PATH`.
struct IndexPositionTests {
    /// Every declaration kind the index defines, every parameter form, and lines where a column counted in bytes,
    /// in UTF-16 units and in characters all differ (`𝒳` is 4 bytes, 2 units, 1 character).
    static let source = """
        /* 𝒳 */ public struct Café<T>: Equatable where T: Equatable {
            var ü = 1, (β, γ) = (2, 3)
            var computed: Int { ü }
            var explicit: Int {
                get { ü }
                set {}
            }
            var observed = 0 {
                willSet {}
                didSet(old) {}
            }
            subscript(index: Int) -> Int { index }
            subscript(label inner: Int) -> Int { get { inner } set(value) {} }
            init(value: Int) {}
            init?(_ failable: Int) { return nil }
            func method(a: Int, _ b: Int, label c: Int, _: Int, d _: Int) {
                func local(e: Int) {}
            }
            static func +++ (lhs: Café, rhs: Café) -> Café { lhs }
            typealias Alias = Int
        }
        extension Café: CustomStringConvertible { /* 𝒳 */ public var description: String { "" } }
        extension Swift.Int { func ext() {} }
        extension [Int] { func sugared() {} }
        extension Int? { func optional() {} }
        final class Klass { deinit {} }
        enum Choice { case a, b(Int), c(x: Int, y: String), d(_ z: Int); indirect case e(Choice) }
        protocol Requirements {
            associatedtype Associated
            var property: Int { get set }
            func requirement(p: Int)
            init(i: Int)
            subscript(s: Int) -> Int { get }
        }
        actor Act { func run() {} }
        infix operator +++
        precedencegroup Tight { higherThan: AdditionPrecedence }
        @freestanding(expression) macro stringify<V>(_ value: V) -> (V, String) = #externalMacro(module: "M", type: "S")
        let global = 1, (𝒳a, 𝒳b) = (2, 3)
        func free(x: Int) -> Int { x }

        """

    @Test func namePositionsAreWhereTheIndexDefinesSymbols() throws {
        let record = try indexRecord(compiling: Self.source)
        let defined = Set(
            record.occurrences.filter { occurrence in
                // A type's generic parameter is a symbol the facts do not record.
                occurrence.roles.contains(.definition) && !occurrence.roles.contains(.implicit)
                    && record.symbols[occurrence.symbol].subkind != .swiftGenericTypeParam
            }.map { Position(line: $0.line, column: $0.column) })

        let facts = FileFacts(parsing: Self.source)
        let declared = facts.declarations.filter { !$0.isLocal && ![.operator, .precedenceGroup].contains($0.kind) }
            .map(\.namePosition)
        let parameters = facts.declarations.flatMap(\.parameters).map(\.position)
        #expect(Set(declared + parameters) == defined)
        #expect(declared.count + parameters.count == defined.count)
        // `Café` is the 24th character, the 25th UTF-16 unit and the 26th byte of its line.
        #expect(defined.contains(Position(line: 1, column: 26)))
    }

    @Test func memberNamesAreWhereTheIndexReferencesMembersAndATupleElementIsWhereItReferencesNothing() throws {
        let source = #"""
            @propertyWrapper public struct Wrapper {
                public var wrappedValue: Int
                public var projectedValue: Int { wrappedValue }
                public init(wrappedValue: Int) { self.wrappedValue = wrappedValue }
            }
            public struct Shelf {
                @Wrapper public var count = 1
                public var `default`: Int { count + $count }
                public static let shared = Shelf()
                public enum Side { case left }
                @inlinable public func pick<T>(_ value: T) -> T { value }
            }
            public func uses(_ shelf: Shelf, pair: (label: Int, Int), side: Shelf.Side) -> [Int] {
                let shared: Shelf = .shared
                return [
                    shelf.count, shelf.$count, shelf.`default`, shared[keyPath: \.$count], shelf[keyPath: \Shelf.count],
                    pair.label, pair.1, Shelf.self.shared.count, "".count,
                ]
            }

            """#
        let record = try indexRecord(compiling: source)
        let referenced = Set(
            record.occurrences.filter { $0.roles.contains(.reference) }.map {
                Position(line: $0.line, column: $0.column)
            })
        let members = FileFacts(parsing: source).memberNames.map(\.position)
        #expect(members.count == 20)
        #expect(members.filter { !referenced.contains($0) } == [Position(line: 17, column: 14)])
    }
}
