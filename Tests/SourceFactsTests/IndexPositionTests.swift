import Foundation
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
        @freestanding(expression) macro stringify<V>(_ value: V) -> (V, String) = #externalMacro(module: "M", type: "S")
        let global = 1, (𝒳a, 𝒳b) = (2, 3)
        func free(x: Int) -> Int { x }

        """

    @Test func namePositionsAreWhereTheIndexDefinesSymbols() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiffery-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            do {
                try FileManager.default.removeItem(at: directory)
            } catch {
                Issue.record(error, "could not remove the fixture store's directory")
            }
        }
        let file = directory.appendingPathComponent("Fixture.swift")
        try Data(Self.source.utf8).write(to: file)
        let store = directory.appendingPathComponent("store").fileSystemPath
        let compilation = try Toolchain.run(
            Toolchain.swiftcOnPath(),
            [
                "-parse-as-library", "-module-name", "Fixture", "-c", file.fileSystemPath,
                "-o", directory.appendingPathComponent("Fixture.o").fileSystemPath, "-index-store-path", store,
            ],
            in: directory.fileSystemPath)
        try #require(compilation.status == 0, "swiftc \(compilation.failure)")

        let contents = try IndexStoreLibrary().readStore(at: store, includingSystemRecords: false)
        let record = try #require(contents.records.first)
        let defined = Set(
            record.occurrences.filter { occurrence in
                // A type's generic parameter is a symbol the facts do not record.
                occurrence.roles.contains(.definition) && !occurrence.roles.contains(.implicit)
                    && record.symbols[occurrence.symbol].subkind != .swiftGenericTypeParam
            }.map { Position(line: $0.line, column: $0.column) })

        let facts = FileFacts(parsing: Self.source)
        let declared = facts.declarations.filter { !$0.isLocal && $0.kind != .operator }.map(\.namePosition)
        let parameters = facts.declarations.flatMap(\.parameters).map(\.position)
        #expect(Set(declared + parameters) == defined)
        #expect(declared.count + parameters.count == defined.count)
        // `Café` is the 24th character, the 25th UTF-16 unit and the 26th byte of its line.
        #expect(defined.contains(Position(line: 1, column: 26)))
    }
}
