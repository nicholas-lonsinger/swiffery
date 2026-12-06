internal import CIndexStore

extension IndexStoreLibrary {
    /// Reads every unit in the store at `path` and each record they depend on.
    ///
    /// - Parameter includingSystemRecords: Whether to read the records that no non-system dependency names.
    ///   Units are read either way.
    public func readStore(at path: String, includingSystemRecords: Bool) throws -> IndexStoreContents {
        let reader = try StoreReader(functions: functions, path: path)
        defer { functions.storeDispose(reader.store) }

        let units = try reader.unitNames().sorted().map(reader.unit(named:))
        var recordNames = Set<String>()
        for unit in units {
            for dependency in unit.dependencies
            where dependency.kind == .record && (includingSystemRecords || !dependency.isSystem) {
                recordNames.insert(dependency.name)
            }
        }
        let records = try recordNames.sorted().map(reader.record(named:))
        return IndexStoreContents(units: units, records: records)
    }
}

/// An open store, read through `functions`.
private struct StoreReader {
    let functions: IndexStoreFunctions
    let path: String
    let store: indexstore_t

    init(functions: IndexStoreFunctions, path: String) throws {
        self.functions = functions
        self.path = path
        store = try functions.checked("could not open the index store at \(path)") {
            functions.storeCreate(path, $0)
        }
    }

    func unitNames() -> [String] {
        var names: [String] = []
        withUnsafeMutablePointer(to: &names) { names in
            _ = functions.storeUnitsApply(store, 0, names) { context, name in
                context!.assumingMemoryBound(to: [String].self).pointee.append(String(name))
                return true
            }
        }
        return names
    }

    func unit(named name: String) throws -> IndexUnit {
        let unit = try functions.checked("could not read unit \(name) of the index store at \(path)") {
            functions.unitReaderCreate(store, name, $0)
        }
        defer { functions.unitReaderDispose(unit) }

        var dependencies: [UnitDependency] = []
        forEachHandle({ functions.unitReaderDependenciesApply(unit, $0, $1) }) { dependency in
            dependencies.append(
                UnitDependency(
                    kind: .init(rawValue: UInt32(bitsOf: functions.unitDependencyGetKind(dependency))),
                    name: String(functions.unitDependencyGetName(dependency)),
                    filePath: String(functions.unitDependencyGetFilePath(dependency)),
                    moduleName: String(functions.unitDependencyGetModuleName(dependency)),
                    isSystem: functions.unitDependencyIsSystem(dependency)))
            return true
        }
        dependencies.sort {
            ($0.kind.rawValue, $0.name, $0.filePath, $0.moduleName, $0.isSystem ? 1 : 0)
                < ($1.kind.rawValue, $1.name, $1.filePath, $1.moduleName, $1.isSystem ? 1 : 0)
        }

        return IndexUnit(
            name: name,
            moduleName: String(functions.unitReaderGetModuleName(unit)),
            mainFile: functions.unitReaderHasMainFile(unit) ? String(functions.unitReaderGetMainFile(unit)) : nil,
            outputFile: String(functions.unitReaderGetOutputFile(unit)),
            target: String(functions.unitReaderGetTarget(unit)),
            workingDirectory: String(functions.unitReaderGetWorkingDir(unit)),
            isSystem: functions.unitReaderIsSystemUnit(unit),
            dependencies: dependencies)
    }

    func record(named name: String) throws -> IndexRecord {
        let failure = "could not read record \(name) of the index store at \(path)"
        let record = try functions.checked(failure) { functions.recordReaderCreate(store, name, $0) }
        defer { functions.recordReaderDispose(record) }

        var symbols = SymbolTable(functions: functions)
        forEachHandle({ functions.recordReaderSymbolsApply(record, false, $0, $1) }) { symbol in
            symbols.cache(symbol!)
            return true
        }

        var occurrences: [SymbolOccurrence] = []
        var symbolless = false
        forEachHandle({ functions.recordReaderOccurrencesApply(record, $0, $1) }) { occurrence in
            guard let symbol = functions.occurrenceGetSymbol(occurrence) else {
                symbolless = true
                return false
            }
            var relations: [SymbolRelation] = []
            forEachHandle({ functions.occurrenceRelationsApply(occurrence, $0, $1) }) { relation in
                guard let related = functions.relationGetSymbol(relation) else {
                    symbolless = true
                    return false
                }
                relations.append(
                    SymbolRelation(
                        symbol: symbols.index(of: related),
                        roles: SymbolRoles(rawValue: UInt64(bitsOf: functions.relationGetRoles(relation)))))
                return true
            }
            if symbolless {
                return false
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
            return true
        }
        guard !symbolless else {
            throw IndexStoreError("\(failure): an occurrence names no symbol")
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
    fileprivate func inDocumentedOrder() -> IndexRecord {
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

/// Runs an `_apply_f` function, giving each handle it hands out to `body` until `body` returns false.
private func forEachHandle(
    _ apply: (UnsafeMutableRawPointer, HandleApplier) -> Bool,
    _ body: (UnsafeMutableRawPointer?) -> Bool
) {
    // The function's result is no failure signal: it is false for a record without symbols, as for a malformed one.
    _ = withoutActuallyEscaping(body) { body in
        withUnsafePointer(to: body) { body in
            apply(UnsafeMutableRawPointer(mutating: body)) { body, handle in
                body!.assumingMemoryBound(to: ((UnsafeMutableRawPointer?) -> Bool).self).pointee(handle)
            }
        }
    }
}

extension IndexStoreFunctions {
    /// Calls a function that returns a handle, or `nil` and an error through its last argument.
    fileprivate func checked<Handle>(
        _ failure: @autoclosure () -> String,
        _ create: (UnsafeMutablePointer<indexstore_error_t?>) -> Handle?
    ) throws -> Handle {
        var error: indexstore_error_t?
        if let handle = create(&error) {
            return handle
        }
        var reason = "no reason given"
        if let error {
            if let description = errorGetDescription(error) {
                reason = String(cString: description)
            }
            errorDispose(error)
        }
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
