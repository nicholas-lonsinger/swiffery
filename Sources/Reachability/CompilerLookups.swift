import IndexStoreReader
import SourceFacts

extension Codebase {
    /// The declarations the compiler finds by a name the source does not write, which the store records no reference
    /// to, each where a record compiles the code that makes the compiler look the name up.
    ///
    /// The compiler looks each name up unqualified, and the code does not compile, or a literal's type changes, without
    /// what the lookup finds (`swiftc` 6.4.2):
    /// - `DefaultDistributedActorSystem`, from the scope around a distributed actor that fixes no actor system of its
    ///   own by a member or generic parameter named `ActorSystem` the actor's compilation declares in it or in an
    ///   extension of it. A local actor, which holds no symbol, is taken to fix none.
    /// - The names `literalTypeNames` gives a literal's kind, from its file's scope, for the literal's default type.
    ///
    /// The lookup finds, at the first scope that has one: a member of an enclosing type, of an extension of it, of a
    /// superclass or of a protocol it conforms to; else one at file scope of the compilation that the file sees; else
    /// one at file scope of a module the compilation loads.
    static func compilerLookups(
        _ model: StoreModel, _ files: [FileFacts], _ declarations: [[Declaration]], _ definedAt: [[Int: SymbolID]],
        _ compiledClauses: [[Bool]], _ loading: Loading
    ) -> [StoreModel.Reference] {
        let names = Set(literalTypeNames.values.joined()).union([defaultActorSystem])
        let typeKinds: Set<SymbolKind> = [.typealias, .struct, .class, .enum]
        // For each name, the declarations of it in each type.
        var members: [String: [SymbolID: [SymbolID]]] = [:]
        // For each name, each definition at file scope, with the file it is visible in alone where it is `private` or
        // `fileprivate`.
        var fileScope: [String: [(symbol: SymbolID, record: RecordID, onlyIn: FileID?)]] = [:]
        // For each type, the records that declare an `ActorSystem` in it.
        var fixing: [SymbolID: [RecordID]] = [:]
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined && typeKinds.contains(symbol.info.kind) {
            let name = symbol.info.name
            if name == "ActorSystem", let type = model.enclosingType(of: id) {
                fixing[type, default: []] += symbol.definitions.map(\.location.record)
            }
            guard names.contains(name) else {
                continue
            }
            if symbol.parent != nil {
                if let type = model.enclosingType(of: id) {
                    members[name, default: [:]][type, default: []].append(id)
                }
                continue
            }
            for (definition, declaration) in zip(symbol.definitions.filter { !$0.isImplicit }, declarations[id]) {
                let isFilePrivate = declaration.modifiers.contains { ["private", "fileprivate"].contains($0.name) }
                fileScope[name, default: []].append(
                    (id, definition.location.record, isFilePrivate ? definition.file : nil))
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
            func isCompiled(_ position: Position) -> Bool {
                facts.innermostClause(containing: position).map { compiledClauses[file][$0] } ?? true
            }
            // What looking `name` up from `scope`, a declaration of the file, or its file scope where `nil`, finds.
            func lookUp(_ name: String, from scope: Int?) -> [SymbolID] {
                var scope = scope
                while let enclosing = scope {
                    scope = facts.declarations[enclosing].parent
                    guard let symbol = definedAt[record][enclosing],
                        [.class, .struct, .enum, .extension].contains(model.symbols[symbol].info.kind)
                    else {
                        continue
                    }
                    let type = model.symbols[symbol].extendedType ?? symbol
                    let inType = sequence(first: type, next: model.superclass(of:)).flatMap { holder in
                        ([holder] + conformances.protocols(of: holder)).flatMap { members[name]?[$0] ?? [] }
                    }
                    if !inType.isEmpty {
                        return inType
                    }
                }
                let definitions = fileScope[name, default: []]
                let own = definitions.filter { isCompiledWith($0.record) && ($0.onlyIn ?? file) == file }
                if !own.isEmpty {
                    return own.map(\.symbol)
                }
                let loadable = loading.loadable(compiling: record)
                return definitions.filter { definition in
                    let modules = model.records[definition.record].modules
                    return definition.onlyIn == nil && !modules.contains(where: recordInfo.modules.contains)
                        && modules.contains { loadable.contains(model.modules[$0]) }
                }.map(\.symbol)
            }

            for (index, actor) in facts.declarations.enumerated()
            where actor.kind == .actor && actor.modifiers.contains(where: { $0.name == "distributed" }) {
                if actor.isLocal {
                    guard isCompiled(actor.namePosition) else {
                        continue
                    }
                } else {
                    guard let symbol = definedAt[record][index],
                        !fixing[symbol, default: []].contains(where: isCompiledWith)
                    else {
                        continue
                    }
                }
                let location = StoreModel.Location(
                    record: record, line: actor.namePosition.line, column: actor.namePosition.column)
                found += Set(lookUp(defaultActorSystem, from: actor.parent)).sorted().map {
                    StoreModel.Reference(target: $0, location: location)
                }
            }
            var literalTypes: [Literal.Kind: [SymbolID]] = [:]
            for literal in facts.literals where isCompiled(literal.position) {
                if literalTypes[literal.kind] == nil {
                    literalTypes[literal.kind] = Set(
                        literalTypeNames[literal.kind, default: []].flatMap { lookUp($0, from: nil) }
                    ).sorted()
                }
                let location = StoreModel.Location(
                    record: record, line: literal.position.line, column: literal.position.column)
                found += literalTypes[literal.kind]!.map { StoreModel.Reference(target: $0, location: location) }
            }
        }
        return found
    }

    private static let defaultActorSystem = "DefaultDistributedActorSystem"

    /// The names whose declarations give a literal of each kind its default type. A string literal of one extended
    /// grapheme cluster takes `UnicodeScalarType`'s where it is one scalar, and else `ExtendedGraphemeClusterType`'s
    /// or `StringLiteralType`'s, by how it is written: each of the three is kept.
    private static let literalTypeNames: [Literal.Kind: [String]] = [
        .integer: ["IntegerLiteralType"],
        .float: ["FloatLiteralType"],
        .boolean: ["BooleanLiteralType"],
        .character: ["UnicodeScalarType", "ExtendedGraphemeClusterType", "StringLiteralType"],
        .string: ["StringLiteralType"],
        .color: ["_ColorLiteralType"],
        .image: ["_ImageLiteralType"],
        .fileReference: ["_FileReferenceLiteralType"],
    ]
}
