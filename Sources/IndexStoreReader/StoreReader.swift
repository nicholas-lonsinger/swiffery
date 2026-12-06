import Foundation
internal import CIndexStore

extension IndexStoreLibrary {
    /// Reads every unit in the store at `path` and each record they depend on.
    ///
    /// - Parameter path: The directory given to the compiler's `-index-store-path`.
    /// - Parameter includingSystemRecords: Whether to read the records that no non-system dependency names.
    ///   Units are read either way.
    public func readStore(at path: String, includingSystemRecords: Bool) throws -> IndexStoreContents {
        let store = try StoreReader(functions: functions, path: path)
        let units = try store.unitNames().sorted().map { try store.unit(named: $0) }
        var recordNames = Set<String>()
        for unit in units {
            for dependency in unit.dependencies
            where dependency.kind == .record && (includingSystemRecords || !dependency.isSystem) {
                recordNames.insert(dependency.name)
            }
        }
        let records = try recordNames.sorted().map { try store.record(named: $0) }
        return IndexStoreContents(units: units, records: records)
    }
}

/// An open store, read through `functions`.
private struct StoreReader: ~Copyable {
    let functions: IndexStoreFunctions
    let path: String
    let store: Owned

    init(functions: IndexStoreFunctions, path: String) throws {
        self.functions = functions
        self.path = path
        store = try functions.create(
            "could not open the index store at \(path)", disposedBy: functions.storeDispose
        ) { functions.storeCreate(path, $0) }
    }

    /// The entries of the store's `v<format version>/units` directory.
    ///
    /// The library lists the same directory but reads a failure to list it, or to finish listing it, as its end.
    func unitNames() throws -> [String] {
        let directory = "v\(functions.formatVersion())/units"
        let units = URL(fileURLWithPath: path, isDirectory: true).appendingPathComponent(directory, isDirectory: true)
        do {
            return try FileManager.default.contentsOfDirectory(atPath: units.fileSystemPath)
        } catch {
            throw IndexStoreError(
                "could not read the index store at \(path): it has no \(directory) directory to list "
                    + "(\(error.localizedDescription)); the path must be the directory given to -index-store-path, "
                    + "written in the format version this libIndexStore reads")
        }
    }

    func unit(named name: String) throws -> IndexUnit {
        let failure = "could not read unit \(name) of the index store at \(path)"
        let unit = try functions.create(failure, disposedBy: functions.unitReaderDispose) {
            functions.unitReaderCreate(store.handle, name, $0)
        }

        var dependencies: [UnitDependency] = []
        let complete = try forEachHandle({ functions.unitReaderDependenciesApply(unit.handle, $0, $1) }) { dependency in
            dependencies.append(
                UnitDependency(
                    kind: .init(rawValue: UInt32(bitsOf: functions.unitDependencyGetKind(dependency))),
                    name: String(functions.unitDependencyGetName(dependency)),
                    filePath: String(functions.unitDependencyGetFilePath(dependency)),
                    moduleName: String(functions.unitDependencyGetModuleName(dependency)),
                    isSystem: functions.unitDependencyIsSystem(dependency)))
        }
        guard complete else {
            throw IndexStoreError(
                "\(failure): its dependencies could not all be read: the library stopped after \(dependencies.count)")
        }
        dependencies.sort {
            ($0.kind.rawValue, $0.name, $0.filePath, $0.moduleName, $0.isSystem ? 1 : 0)
                < ($1.kind.rawValue, $1.name, $1.filePath, $1.moduleName, $1.isSystem ? 1 : 0)
        }

        return IndexUnit(
            name: name,
            moduleName: String(functions.unitReaderGetModuleName(unit.handle)),
            mainFile: functions.unitReaderHasMainFile(unit.handle)
                ? String(functions.unitReaderGetMainFile(unit.handle)) : nil,
            outputFile: String(functions.unitReaderGetOutputFile(unit.handle)),
            target: String(functions.unitReaderGetTarget(unit.handle)),
            workingDirectory: String(functions.unitReaderGetWorkingDir(unit.handle)),
            isSystem: functions.unitReaderIsSystemUnit(unit.handle),
            dependencies: dependencies)
    }

    func record(named name: String) throws -> IndexRecord {
        let failure = "could not read record \(name) of the index store at \(path)"
        let record = try functions.create(failure, disposedBy: functions.recordReaderDispose) {
            functions.recordReaderCreate(store.handle, name, $0)
        }

        var symbols = SymbolTable(functions: functions)
        let allSymbols = try forEachHandle({ functions.recordReaderSymbolsApply(record.handle, false, $0, $1) }) {
            symbol in symbols.cache(symbol!)
        }
        guard allSymbols else {
            throw IndexStoreError(
                "\(failure): its symbols could not all be read: the library stopped after \(symbols.symbols.count)")
        }

        var occurrences: [SymbolOccurrence] = []
        let allOccurrences = try forEachHandle({ functions.recordReaderOccurrencesApply(record.handle, $0, $1) }) {
            occurrence in
            guard let symbol = functions.occurrenceGetSymbol(occurrence) else {
                throw IndexStoreError("\(failure): an occurrence names no symbol")
            }
            var relations: [SymbolRelation] = []
            let allRelations = try forEachHandle({ functions.occurrenceRelationsApply(occurrence, $0, $1) }) {
                relation in
                guard let related = functions.relationGetSymbol(relation) else {
                    throw IndexStoreError("\(failure): an occurrence's relation names no symbol")
                }
                relations.append(
                    SymbolRelation(
                        symbol: symbols.index(of: related),
                        roles: SymbolRoles(rawValue: UInt64(bitsOf: functions.relationGetRoles(relation)))))
            }
            guard allRelations else {
                throw IndexStoreError("\(failure): an occurrence's relations could not all be read")
            }
            var line: UInt32 = 0
            var column: UInt32 = 0
            functions.occurrenceGetLineColumn(occurrence, &line, &column)
            occurrences.append(
                SymbolOccurrence(
                    symbol: symbols.index(of: symbol),
                    roles: SymbolRoles(rawValue: UInt64(bitsOf: functions.occurrenceGetRoles(occurrence))),
                    line: Int(line),
                    column: Int(column),
                    relations: relations))
        }
        // A record without symbols has no occurrences block, whose absence the library reports as it does a
        // malformed block.
        guard allOccurrences || symbols.symbols.isEmpty else {
            throw IndexStoreError(
                "\(failure): its occurrences could not all be read: the library stopped after \(occurrences.count)")
        }
        return IndexRecord(name: name, symbols: symbols.symbols, occurrences: occurrences).inDocumentedOrder()
    }
}

/// A record's symbols, converted from their handles.
private struct SymbolTable {
    let functions: IndexStoreFunctions
    private(set) var symbols: [IndexSymbol] = []
    /// The symbols that `symbols_apply` hands out with caching on, which the record reader keeps until it is
    /// disposed, so that each handle names one symbol.
    private var cached: [UnsafeMutableRawPointer: Int] = [:]

    init(functions: IndexStoreFunctions) {
        self.functions = functions
    }

    mutating func cache(_ handle: indexstore_symbol_t) {
        cached[handle] = append(handle)
    }

    /// The symbol's index, converting it anew unless it was cached.
    mutating func index(of handle: indexstore_symbol_t) -> Int {
        cached[handle] ?? append(handle)
    }

    private mutating func append(_ handle: indexstore_symbol_t) -> Int {
        symbols.append(
            IndexSymbol(
                usr: String(functions.symbolGetUSR(handle)),
                name: String(functions.symbolGetName(handle)),
                kind: SymbolKind(rawValue: UInt32(bitsOf: functions.symbolGetKind(handle))),
                subkind: SymbolSubkind(rawValue: UInt32(bitsOf: functions.symbolGetSubkind(handle))),
                properties: SymbolProperties(rawValue: UInt64(bitsOf: functions.symbolGetProperties(handle))),
                language: SymbolLanguage(rawValue: UInt32(bitsOf: functions.symbolGetLanguage(handle)))))
        return symbols.count - 1
    }
}

extension IndexRecord {
    /// The record in the order its properties document, with equal symbols merged.
    func inDocumentedOrder() -> IndexRecord {
        let order = symbols.indices.sorted { symbols[$0].precedes(symbols[$1]) }
        var sortedSymbols: [IndexSymbol] = []
        sortedSymbols.reserveCapacity(symbols.count)
        var renumbered = [Int](repeating: 0, count: symbols.count)
        for index in order {
            if sortedSymbols.last != symbols[index] {
                sortedSymbols.append(symbols[index])
            }
            renumbered[index] = sortedSymbols.count - 1
        }
        let sortedOccurrences = occurrences.map { occurrence in
            SymbolOccurrence(
                symbol: renumbered[occurrence.symbol],
                roles: occurrence.roles,
                line: occurrence.line,
                column: occurrence.column,
                relations: occurrence.relations.map {
                    SymbolRelation(symbol: renumbered[$0.symbol], roles: $0.roles)
                }.sorted { $0.precedes($1) })
        }.sorted { $0.precedes($1) }
        return IndexRecord(name: name, symbols: sortedSymbols, occurrences: sortedOccurrences)
    }
}

extension IndexSymbol {
    fileprivate func precedes(_ other: IndexSymbol) -> Bool {
        (usr, name, kind.rawValue, subkind.rawValue, language.rawValue, properties.rawValue)
            < (other.usr, other.name, other.kind.rawValue, other.subkind.rawValue, other.language.rawValue,
                other.properties.rawValue)
    }
}

extension SymbolOccurrence {
    fileprivate func precedes(_ other: SymbolOccurrence) -> Bool {
        let key = (line, column, symbol, roles.rawValue)
        let otherKey = (other.line, other.column, other.symbol, other.roles.rawValue)
        if key != otherKey {
            return key < otherKey
        }
        return relations.lexicographicallyPrecedes(other.relations) { $0.precedes($1) }
    }
}

extension SymbolRelation {
    fileprivate func precedes(_ other: SymbolRelation) -> Bool {
        (symbol, roles.rawValue) < (other.symbol, other.roles.rawValue)
    }
}

/// The callback of the `_apply_f` functions that hand out handles.
private typealias HandleApplier = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> Bool

/// Runs an `_apply_f` function, giving each handle it hands out to `body`, and returns the function's result:
/// whether it handed out every handle.
///
/// An error `body` throws stops the function and is rethrown.
private func forEachHandle(
    _ apply: (UnsafeMutableRawPointer, HandleApplier) -> Bool,
    _ body: (UnsafeMutableRawPointer?) throws -> Void
) throws -> Bool {
    try withoutActuallyEscaping(body) { body in
        var visit = HandleVisit(body: body)
        let complete = withUnsafeMutablePointer(to: &visit) { visit in
            apply(UnsafeMutableRawPointer(visit)) { visit, handle in
                visit!.assumingMemoryBound(to: HandleVisit.self).pointee.take(handle)
            }
        }
        if let error = visit.error {
            throw error
        }
        return complete
    }
}

/// The context `forEachHandle` hands its `_apply_f` function.
private struct HandleVisit {
    let body: (UnsafeMutableRawPointer?) throws -> Void
    var error: (any Error)?

    /// Gives `handle` to `body`, returning whether the function should go on.
    mutating func take(_ handle: UnsafeMutableRawPointer?) -> Bool {
        do {
            try body(handle)
            return true
        } catch {
            self.error = error
            return false
        }
    }
}

/// A library function that disposes of a handle.
private typealias Dispose = @convention(c) (UnsafeMutableRawPointer?) -> Void

/// A handle the library created, disposed with this value.
private struct Owned: ~Copyable {
    let handle: UnsafeMutableRawPointer
    private let dispose: Dispose

    init(_ handle: UnsafeMutableRawPointer, disposedBy dispose: @escaping Dispose) {
        self.handle = handle
        self.dispose = dispose
    }

    deinit {
        dispose(handle)
    }
}

extension IndexStoreFunctions {
    /// Calls a function that returns a handle, or `nil` and an error through its last argument, and owns the handle.
    fileprivate func create(
        _ failure: @autoclosure () -> String,
        disposedBy dispose: @escaping Dispose,
        _ create: (UnsafeMutablePointer<indexstore_error_t?>) -> UnsafeMutableRawPointer?
    ) throws -> Owned {
        var error: indexstore_error_t?
        if let handle = create(&error) {
            return Owned(handle, disposedBy: dispose)
        }
        guard let error else {
            throw IndexStoreError("\(failure()): no reason given")
        }
        let owned = Owned(error, disposedBy: errorDispose)
        let reason = errorGetDescription(owned.handle).map { String(cString: $0) } ?? "no reason given"
        throw IndexStoreError("\(failure()): \(reason)")
    }
}

extension String {
    fileprivate init(_ string: indexstore_string_ref_t) {
        self.init(decoding: UnsafeRawBufferPointer(start: string.data, count: string.length), as: UTF8.self)
    }
}

extension FixedWidthInteger {
    // Whether indexstore.h's types import as structs or as integers differs by platform.
    fileprivate init<Value: RawRepresentable>(bitsOf value: Value) where Value.RawValue: BinaryInteger {
        self.init(truncatingIfNeeded: value.rawValue)
    }

    fileprivate init<Value: BinaryInteger>(bitsOf value: Value) {
        self.init(truncatingIfNeeded: value)
    }
}
