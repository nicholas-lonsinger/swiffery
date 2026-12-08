import IndexStoreReader
import SourceFacts

extension Codebase {
    /// The `DefaultDistributedActorSystem` each distributed actor takes its actor system from, which the store records
    /// no reference to, each where a record that compiles the actor declares the actor.
    ///
    /// The `distributed` modifier makes the compiler look the name up unqualified from the scope around an actor that
    /// fixes no actor system of its own, by a member or generic parameter named `ActorSystem` the actor's compilation
    /// declares in it or in an extension of it; the actor does not compile without what the lookup finds (`swiftc`
    /// 6.4.2). The lookup finds, at the first scope that has one, a member of an enclosing type, of an extension of it,
    /// of a superclass or of a protocol it conforms to; else one at file scope of the actor's compilation that the file
    /// sees; else one at file scope of a module an import loads. A local actor, which holds no symbol, is taken to fix
    /// none.
    static func defaultActorSystems(
        _ model: StoreModel, _ files: [FileFacts], _ declarations: [[Declaration]], _ definedAt: [[Int: SymbolID]],
        _ compiledClauses: [[Bool]], _ loading: Loading
    ) -> [StoreModel.Reference] {
        let typeKinds: Set<SymbolKind> = [.typealias, .struct, .class, .enum]
        var members: [SymbolID: [SymbolID]] = [:]
        // Each definition at file scope, with the file it is visible in alone where it is `private` or `fileprivate`.
        var fileScope: [(symbol: SymbolID, record: RecordID, onlyIn: FileID?)] = []
        // For each type, the records that declare an `ActorSystem` in it.
        var fixing: [SymbolID: [RecordID]] = [:]
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined && typeKinds.contains(symbol.info.kind) {
            if symbol.info.name == "ActorSystem", let type = model.enclosingType(of: id) {
                fixing[type, default: []] += symbol.definitions.map(\.location.record)
            }
            guard symbol.info.name == "DefaultDistributedActorSystem" else {
                continue
            }
            if symbol.parent != nil {
                if let type = model.enclosingType(of: id) {
                    members[type, default: []].append(id)
                }
                continue
            }
            for (definition, declaration) in zip(symbol.definitions.filter { !$0.isImplicit }, declarations[id]) {
                let isFilePrivate = declaration.modifiers.contains { ["private", "fileprivate"].contains($0.name) }
                fileScope.append((id, definition.location.record, isFilePrivate ? definition.file : nil))
            }
        }
        guard !members.isEmpty || !fileScope.isEmpty else {
            return []
        }
        let conformances = Conformances(model)
        func compilations(of record: RecordID) -> Set<Int> {
            Set(loading.compilationsOfRecord[record, default: []])
        }

        var found: [StoreModel.Reference] = []
        for (record, recordInfo) in model.records.enumerated() {
            guard let file = recordInfo.file else {
                continue
            }
            let facts = files[file]
            let compiling = compilations(of: record)
            func isCompiledWith(_ other: RecordID) -> Bool {
                !compilations(of: other).isDisjoint(with: compiling)
            }
            for (index, actor) in facts.declarations.enumerated()
            where actor.kind == .actor && actor.modifiers.contains(where: { $0.name == "distributed" }) {
                if actor.isLocal {
                    guard actor.clause.map({ compiledClauses[file][$0] }) ?? true else {
                        continue
                    }
                } else {
                    guard let symbol = definedAt[record][index],
                        !fixing[symbol, default: []].contains(where: isCompiledWith)
                    else {
                        continue
                    }
                }
                var systems: [SymbolID] = []
                var scope = actor.parent
                while let enclosing = scope, systems.isEmpty {
                    scope = facts.declarations[enclosing].parent
                    guard let symbol = definedAt[record][enclosing],
                        [.class, .struct, .enum, .extension].contains(model.symbols[symbol].info.kind)
                    else {
                        continue
                    }
                    let type = model.symbols[symbol].extendedType ?? symbol
                    for holder in sequence(first: type, next: model.superclass(of:)) {
                        for declaring in [holder] + conformances.protocols(of: holder) {
                            systems += members[declaring, default: []]
                        }
                    }
                }
                if systems.isEmpty {
                    systems = fileScope.filter { isCompiledWith($0.record) && ($0.onlyIn ?? file) == file }.map(\.symbol)
                }
                if systems.isEmpty {
                    let loadable = loading.loadable(compiling: record)
                    systems = fileScope.filter { definition in
                        let modules = model.records[definition.record].modules
                        return definition.onlyIn == nil && !modules.contains(where: recordInfo.modules.contains)
                            && modules.contains { loadable.contains(model.modules[$0]) }
                    }.map(\.symbol)
                }
                let location = StoreModel.Location(
                    record: record, line: actor.namePosition.line, column: actor.namePosition.column)
                found += Set(systems).sorted().map { StoreModel.Reference(target: $0, location: location) }
            }
        }
        return found
    }
}
