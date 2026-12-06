import Foundation
import Testing

@testable import IndexStoreReader

/// Expectations worked by hand from the sources in `Fixtures`, Swift's mangling, and how Swift's indexer reports
/// declarations and references.
@Suite(.fixtureStore)
struct ReadingAStoreTests {
    let fixture: FixtureStore

    init() throws {
        fixture = try #require(FixtureStore.current)
    }

    @Test func unitsDescribeTheirCompilations() throws {
        let shapes = try fixture.unit(compiling: fixture.shapesSource)
        #expect(shapes.moduleName == "Shapes")
        #expect(samePath(shapes.outputFile, fixture.shapesObject))
        #expect(shapes.target == fixture.triple)
        #expect(samePath(shapes.workingDirectory, fixture.directory))
        #expect(!shapes.isSystem)
        let records = shapes.dependencies.filter { $0.kind == .record }
        #expect(records.count == 1)
        #expect(records.allSatisfy { samePath($0.filePath, fixture.shapesSource) && !$0.isSystem })

        // The standard library is a system module, which a compilation indexes into a unit of its own.
        let swift = try #require(shapes.dependencies.first { $0.kind == .unit && $0.moduleName == "Swift" })
        #expect(swift.isSystem)
        let swiftUnit = try #require(fixture.contents.units.first { $0.name == swift.name })
        #expect(swiftUnit.moduleName == "Swift")
        #expect(swiftUnit.mainFile == nil)
        #expect(swiftUnit.isSystem)

        let app = try fixture.unit(compiling: fixture.appSource)
        #expect(app.moduleName == "App")
        #expect(samePath(app.outputFile, fixture.appObject))
        // A user module is not indexed by the compilations that import it, so its unit has no name.
        let shapesModule = try #require(app.dependencies.first { $0.moduleName == "Shapes" })
        #expect(shapesModule.kind == .unit)
        #expect(shapesModule.name.isEmpty)
        #expect(samePath(shapesModule.filePath, fixture.shapesModule))
        #expect(!shapesModule.isSystem)
    }

    @Test func aWitnessOverridesItsRequirement() throws {
        let record = try fixture.record(of: fixture.shapesSource)
        let shape = try record.symbol("Shape", .protocol)
        let square = try record.symbol("Square", .struct)
        let requirement = try record.symbol(usr: "s:6Shapes5ShapeP8describeSSyF")
        let witness = try record.symbol(usr: "s:6Shapes6SquareV8describeSSyF")
        #expect(record.symbols[requirement].kind == .instanceMethod)
        #expect(record.symbols[witness].kind == .instanceMethod)
        #expect(record.occurrences(of: requirement) == [Seen(3, 10, [.definition, .dynamic, .childOf], [shape: .childOf])])
        #expect(
            record.occurrences(of: witness) == [
                Seen(17, 17, [.definition, .childOf, .overrideOf], [square: .childOf, requirement: .overrideOf])
            ])
    }

    @Test func aConformanceIsABaseOfTheConformingType() throws {
        let record = try fixture.record(of: fixture.shapesSource)
        let shape = try record.symbol("Shape", .protocol)
        let square = try record.symbol("Square", .struct)
        #expect(
            record.occurrences(of: shape) == [
                Seen(1, 17, [.definition]),
                Seen(6, 23, [.reference, .baseOf], [square: .baseOf]),
            ])
    }

    @Test func aClassMethodOverridesItsSuperclasssMethod() throws {
        let record = try fixture.record(of: fixture.shapesSource)
        let vehicle = try record.symbol("Vehicle", .class)
        let truck = try record.symbol("Truck", .class)
        let honk = try record.symbol(usr: "s:6Shapes7VehicleC4honkSSyF")
        let override = try record.symbol(usr: "s:6Shapes5TruckC4honkSSyF")
        #expect(
            record.occurrences(of: vehicle) == [
                Seen(22, 12, [.definition]),
                Seen(30, 27, [.reference, .baseOf], [truck: .baseOf]),
            ])
        #expect(record.occurrences(of: honk) == [Seen(25, 15, [.definition, .dynamic, .childOf], [vehicle: .childOf])])
        #expect(
            record.occurrences(of: override) == [
                Seen(31, 26, [.definition, .childOf, .overrideOf], [truck: .childOf, honk: .overrideOf])
            ])
    }

    @Test func aCallAcrossModulesNamesTheCalleeByItsUSR() throws {
        let shapes = try fixture.record(of: fixture.shapesSource)
        let record = try fixture.record(of: fixture.appSource)
        let report = try record.symbol("makeReport()", .function)
        let square = try record.symbol("Square", .struct)
        let initializer = try record.symbol("init(side:)", .constructor)
        let describe = try record.symbol(usr: "s:6Shapes6SquareV8describeSSyF")
        let caller: [Int: SymbolRoles] = [report: [.calledBy, .containedBy]]
        #expect(record.occurrences(of: square) == [Seen(4, 18, [.reference, .containedBy], [report: .containedBy])])
        #expect(record.occurrences(of: initializer) == [Seen(4, 18, [.reference, .call, .calledBy, .containedBy], caller)])
        #expect(record.occurrences(of: describe) == [Seen(5, 19, [.reference, .call, .calledBy, .containedBy], caller)])

        for symbol in [square, initializer, describe] {
            let definition = try shapes.symbol(usr: record.symbols[symbol].usr)
            #expect(shapes.symbols[definition] == record.symbols[symbol])
        }
    }

    @Test func anAccessorPairBelongsToItsProperty() throws {
        let record = try fixture.record(of: fixture.shapesSource)
        let counter = try record.symbol("Counter", .struct)
        let storage = try record.symbol("storage", .instanceProperty)
        let value = try record.symbol(usr: "s:6Shapes7CounterV5valueSivp")
        let getter = try record.symbol(usr: "s:6Shapes7CounterV5valueSivg")
        let setter = try record.symbol(usr: "s:6Shapes7CounterV5valueSivs")
        let fetch = try record.symbol("fetch()", .instanceMethod)
        #expect(record.symbols[getter].kind == .instanceMethod)
        #expect(record.symbols[getter].subkind == .accessorGetter)
        #expect(record.symbols[setter].kind == .instanceMethod)
        #expect(record.symbols[setter].subkind == .accessorSetter)

        let accessor: [Int: SymbolRoles] = [value: [.childOf, .accessorOf]]
        #expect(record.occurrences(of: value) == [Seen(39, 16, [.definition, .childOf], [counter: .childOf])])
        #expect(record.occurrences(of: getter) == [Seen(40, 9, [.definition, .childOf, .accessorOf], accessor)])
        #expect(record.occurrences(of: setter) == [Seen(41, 9, [.definition, .childOf, .accessorOf], accessor)])
        #expect(
            record.occurrences(of: storage) == [
                Seen(37, 17, [.definition, .childOf], [counter: .childOf]),
                Seen(40, 15, [.reference, .read, .containedBy], [getter: .containedBy]),
                Seen(41, 15, [.reference, .write, .containedBy], [setter: .containedBy]),
                Seen(45, 9, [.reference, .read, .containedBy], [fetch: .containedBy]),
            ])
    }

    @Test func anAsyncFunctionHasTheAsyncProperty() throws {
        let record = try fixture.record(of: fixture.shapesSource)
        let fetch = try record.symbol("fetch()", .instanceMethod)
        let describe = try record.symbol(usr: "s:6Shapes6SquareV8describeSSyF")
        #expect(record.symbols[fetch].properties.contains(.swiftAsync))
        #expect(!record.symbols[describe].properties.contains(.swiftAsync))
        #expect(record.symbols.allSatisfy { $0.language == .swift })
    }

    @Test func aColumnCountsUTF8BytesFromOne() throws {
        let record = try fixture.record(of: fixture.appSource)
        let report = try record.symbol("makeReport()", .function)
        let again = try record.symbol("reportAgain()", .function)
        // Line 9 is a tab, then `/* é */ `, eight characters in nine bytes, then `makeReport`.
        #expect(
            record.occurrences(of: report) == [
                Seen(3, 13, [.definition]),
                Seen(9, 11, [.reference, .call, .calledBy, .containedBy], [again: [.calledBy, .containedBy]]),
            ])
    }

    @Test func unitsAndEachUnitsDependenciesAreSorted() {
        let names = fixture.contents.units.map(\.name)
        #expect(names == names.sorted())
        for unit in fixture.contents.units {
            let keys = unit.dependencies.map {
                ($0.kind.rawValue, $0.name, $0.filePath, $0.moduleName, $0.isSystem ? 1 : 0)
            }
            #expect(zip(keys, keys.dropFirst()).allSatisfy { $0 <= $1 }, "dependencies of \(unit.name)")
        }
    }

    @Test func aPathThatIsNotAStoreFailsToRead() throws {
        let otherVersion = try fixture.copyOfStore()
        try FileManager.default.moveItem(atPath: path(otherVersion, "v5"), toPath: path(otherVersion, "v4"))
        let paths = [
            fixture.directory,
            path(fixture.store, "v5"),
            fixture.shapesObject,
            otherVersion,
        ]
        for path in paths {
            let error = #expect(throws: IndexStoreError.self, "\(path)") {
                try fixture.library.readStore(at: path, includingSystemRecords: true)
            }
            #expect(error?.description.contains(path) == true)
            #expect(error?.description.contains("-index-store-path") == true)
        }
    }

    @Test func aRecordWhoseOccurrencesCannotBeReadFailsTheRead() throws {
        let store = try fixture.copyOfStore()
        let record = try fixture.record(of: fixture.shapesSource)
        // A record sits in a directory named for its name's last two characters.
        let file = path(store, "v5", "records", String(record.name.suffix(2)), record.name)
        // The occurrences block: its abbreviation definition takes 85 bits, so the first occurrence starts there.
        try spoilFirstRecord(ofBlock: 11, atBit: 85, in: file)
        let error = try #require(throws: IndexStoreError.self) {
            try fixture.library.readStore(at: store, includingSystemRecords: false)
        }
        #expect(error.description.contains(record.name))
    }

    @Test func aUnitWhoseDependenciesCannotBeReadFailsTheRead() throws {
        let store = try fixture.copyOfStore()
        let unit = try fixture.unit(compiling: fixture.shapesSource)
        let file = path(store, "v5", "units", unit.name)
        // The dependencies block: its abbreviation definition takes 75 bits, so the first dependency starts there.
        try spoilFirstRecord(ofBlock: 10, atBit: 75, in: file)
        let error = try #require(throws: IndexStoreError.self) {
            try fixture.library.readStore(at: store, includingSystemRecords: false)
        }
        #expect(error.description.contains(unit.name))
    }

    @Test func twoReadsOfAStoreAreEqual() throws {
        #expect(try fixture.library.readStore(at: fixture.store, includingSystemRecords: true) == fixture.contents)
    }

    @Test func skippingSystemRecordsKeepsTheSourceFilesRecords() throws {
        let skipping = try fixture.library.readStore(at: fixture.store, includingSystemRecords: false)
        let sourceRecords = try [fixture.record(of: fixture.shapesSource), fixture.record(of: fixture.appSource)]
        #expect(skipping.units == fixture.contents.units)
        #expect(skipping.records == sourceRecords.sorted { $0.name < $1.name })
        #expect(fixture.contents.records.count > sourceRecords.count)
    }
}

/// An occurrence as a test states it, relations keyed by the related symbol's index in its record.
struct Seen: Equatable, CustomStringConvertible {
    let line: Int
    let column: Int
    let roles: SymbolRoles
    let relations: [Int: SymbolRoles]

    init(_ line: Int, _ column: Int, _ roles: SymbolRoles, _ relations: [Int: SymbolRoles] = [:]) {
        self.line = line
        self.column = column
        self.roles = roles
        self.relations = relations
    }

    var description: String {
        let relations = relations.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value.rawValue)" }
        return "\(line):\(column) roles \(roles.rawValue) relations [\(relations.joined(separator: ", "))]"
    }
}

extension IndexRecord {
    func symbol(usr: String) throws -> Int {
        try #require(symbols.firstIndex { $0.usr == usr })
    }

    func symbol(_ name: String, _ kind: SymbolKind) throws -> Int {
        let matches = symbols.indices.filter { symbols[$0].name == name && symbols[$0].kind == kind }
        try #require(matches.count == 1, "\(matches.count) symbols named \(name)")
        return matches[0]
    }

    func occurrences(of symbol: Int) -> [Seen] {
        occurrences.filter { $0.symbol == symbol }.map { occurrence in
            // A relation that repeats a symbol would collapse here and fail the comparison.
            let relations = Dictionary(occurrence.relations.map { ($0.symbol, $0.roles) }) { _, _ in [] }
            return Seen(occurrence.line, occurrence.column, occurrence.roles, relations)
        }
    }
}

extension FixtureStore {
    func unit(compiling source: String) throws -> IndexUnit {
        try #require(contents.units.first { $0.mainFile.map { samePath($0, source) } ?? false })
    }

    func record(of source: String) throws -> IndexRecord {
        let unit = try unit(compiling: source)
        let dependency = try #require(unit.dependencies.first { $0.kind == .record })
        return try #require(contents.records.first { $0.name == dependency.name })
    }
}

extension FixtureStore {
    /// A copy of the store, removed with the fixture.
    func copyOfStore() throws -> String {
        let copy = path(directory, "copies", UUID().uuidString)
        try FileManager.default.createDirectory(atPath: copy, withIntermediateDirectories: true)
        let store = path(copy, "store")
        try FileManager.default.copyItem(atPath: self.store, toPath: store)
        return store
    }
}

/// Points the first record of a top-level block of an index store file at abbreviation 7, which no block of a
/// record or unit defines, so that reading the block stops there with an error.
///
/// The file is an LLVM bitstream: a 4-byte magic number, then blocks, each starting on a 32-bit boundary with a
/// word holding ENTER_SUBBLOCK in 2 bits, the block ID in 8 and the block's abbreviation width (3) in 4, and a word
/// holding the block's length in words. The first record's 3-bit abbreviation ID is at `bit` after those words.
func spoilFirstRecord(ofBlock block: UInt32, atBit bit: Int, in file: String) throws {
    var bytes = try [UInt8](Data(contentsOf: URL(fileURLWithPath: file)))
    func word(at offset: Int) -> UInt32 {
        bytes[offset..<offset + 4].reversed().reduce(0) { $0 << 8 | UInt32($1) }
    }
    var offset = 4
    while offset + 8 <= bytes.count && word(at: offset) != (3 << 10 | block << 2 | 1) {
        offset += 8 + 4 * Int(word(at: offset + 4))
    }
    try #require(offset + 8 <= bytes.count, "\(file) has no block \(block)")
    let byte = offset + 8 + bit / 8
    let shift = UInt8(bit % 8)
    try #require(bytes[byte] >> shift & 0b111 == 4, "block \(block) of \(file) has no record at bit \(bit)")
    bytes[byte] |= 0b111 << shift
    try Data(bytes).write(to: URL(fileURLWithPath: file))
}

/// `base` with `components` appended.
func path(_ base: String, _ components: String...) -> String {
    components.reduce(URL(fileURLWithPath: base, isDirectory: true)) { $0.appendingPathComponent($1) }.fileSystemPath
}

/// Whether two paths name one file, however each is spelled.
func samePath(_ first: String, _ second: String) -> Bool {
    func resolved(_ path: String) -> String {
        URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
    }
    return resolved(first) == resolved(second)
}
