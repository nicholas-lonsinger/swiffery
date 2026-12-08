import IndexStoreReader
import SourceFacts

/// The first-party code as an index store and the files it compiled record it, joined by position.
///
/// Each definition the compiler did not write is joined to the declaration its file writes where the store places
/// it. Only parameters and generic parameters have no declaration of their own in a file's facts; any other
/// definition without one means the store and the file disagree, and fails the join.
///
/// A declaration with no definition where it is written is not compiled as a declaration in this build: it is in a
/// clause this build did not compile, is local to a body, is an operator, a precedence group or an empty extension, or
/// a macro's expansion replaced it. It holds no symbol, so neither an ignore directive on it nor a reference written in
/// it that the store attributes to no declaration, as an empty extension's reference to its type, keeps anything
/// alive. The store attributes the references written in a local declaration to the declaration around it, and records
/// none in the other kinds.
struct Codebase {
    /// The flag a debug build sets and a release build does not.
    static let debugFlag = "DEBUG"

    let model: StoreModel
    /// The facts of each file in `model.files`.
    let files: [FileFacts]
    /// For each symbol, the declarations its definitions are written as; none for a symbol only the compiler wrote,
    /// for a parameter, or for one outside the analyzed code.
    let declarations: [[Declaration]]
    /// Every use the store attributes to a declaration, each reference it attributes to none that is written in a
    /// declaration holding a symbol in the same record, as that declaration's use, and each use of an associated type
    /// that naming a type witness the compiler infers makes.
    let uses: [StoreModel.Use]
    /// The references no relation attributes that are written outside every declaration — top-level code, or a
    /// freestanding macro's arguments at file scope — or in a file outside the first-party ones, and each to an
    /// associated type that naming a type witness the compiler infers outside every declaration makes.
    let unattributedReferences: [StoreModel.Reference]
    /// For each symbol, whether a build without `debugFlag` may compile it: it is outside the analyzed code, or one of
    /// its definitions is written where such a build may compile code.
    let ships: [Bool]
    /// For each file, whether a record of it compiled each of its clauses, in the order of `FileFacts.clauses`.
    ///
    /// A clause is compiled when the store holds an occurrence written in its range: the compiler indexes only the code
    /// it type-checks, which in an `#if` block is the code of the one clause whose condition held, and a clause nested
    /// in another is compiled only if that one is. A clause in which the compiler records nothing, as one holding only
    /// literals, counts as not compiled.
    let compiledClauses: [[Bool]]
    /// The classes declared in a body that declare a superclass, once for each reference to it the store records.
    let localSubclasses: [LocalSubclass]
    /// For each record, the symbol it defines at each declaration of its file, by index in the file's declarations.
    let definedAt: [[Int: SymbolID]]
    /// What the files write of the types members are named on.
    let writtenTypes: WrittenTypes
    /// The declarations the compiler finds by a name the source does not write, at the code that makes it look the
    /// name up; `uses` and `unattributedReferences` hold each too.
    let compilerLookups: [StoreModel.Reference]

    /// A class declared in a body, which holds no symbol, nor do its members.
    struct LocalSubclass {
        let superclass: SymbolID
        /// The declaration the store attributes the reference to the superclass to: the one around the class.
        let user: SymbolID
        /// The declarations written directly in it.
        let members: [Declaration]
    }

    /// - Throws: `ScanError` when a file does not declare what the store defines in it.
    init(model: StoreModel, files: [FileFacts], loading: Loading) throws {
        var model = model
        self.files = files
        let declarationsByName = files.map { facts in
            Dictionary(
                facts.declarations.indices.map { (facts.declarations[$0].namePosition, $0) },
                uniquingKeysWith: { first, _ in first })
        }

        var declarations = [[Declaration]](repeating: [], count: model.symbols.count)
        var definedAt = [[Int: SymbolID]](repeating: [:], count: model.records.count)
        for (id, symbol) in model.symbols.enumerated() where symbol.info.hasDeclaration {
            for definition in symbol.definitions where !definition.isImplicit {
                let location = definition.location
                guard let index = declarationsByName[definition.file][location.position] else {
                    throw ScanError(
                        "\(model.files[definition.file].path):\(location.line):\(location.column): the index store "
                            + "defines '\(symbol.info.name)' here, and the file declares nothing at this position; "
                            + "rebuild so that the store matches the source files")
                }
                declarations[id].append(files[definition.file].declarations[index])
                definedAt[location.record][index] = id
            }
        }
        self.declarations = declarations
        self.definedAt = definedAt
        model.addSugaredTypeCalls(files, declarations, loading)
        self.model = model
        writtenTypes = WrittenTypes(model, declarations)

        var compiledClauses = files.map { [Bool](repeating: false, count: $0.clauses.count) }
        func noteCompiled(at location: StoreModel.Location) {
            guard let file = model.records[location.record].file, !files[file].clauses.isEmpty else {
                return
            }
            var clause = files[file].innermostClause(containing: location.position)
            while let index = clause, !compiledClauses[file][index] {
                compiledClauses[file][index] = true
                clause = files[file].clauses[index].parent
            }
        }
        for symbol in model.symbols {
            symbol.definitions.forEach { noteCompiled(at: $0.location) }
        }
        model.uses.forEach { noteCompiled(at: $0.location) }
        model.unattributedReferences.forEach { noteCompiled(at: $0.location) }
        self.compiledClauses = compiledClauses

        var uses = model.uses
        var unattributedReferences: [StoreModel.Reference] = []
        func add(_ target: SymbolID, at location: StoreModel.Location) {
            switch Site(of: location, model, files, definedAt[location.record]) {
            case .declaration(let user):
                uses.append(StoreModel.Use(user: user, target: target, location: location))
            case .declarationWithoutSymbol:
                break
            case .outsideDeclarations:
                unattributedReferences.append(StoreModel.Reference(target: target, location: location))
            }
        }
        for reference in model.unattributedReferences {
            add(reference.target, at: reference.location)
        }
        for (target, location) in Self.typeWitnessNames(model, files, compiledClauses, writtenTypes) {
            add(target, at: location)
        }
        compilerLookups = Self.compilerLookups(model, files, declarations, definedAt, compiledClauses, loading)
        for reference in compilerLookups {
            add(reference.target, at: reference.location)
        }
        self.uses = uses
        self.unattributedReferences = unattributedReferences

        var localClasses: [FilePosition: [Declaration]] = [:]
        for (file, facts) in files.enumerated() {
            for (index, declaration) in facts.declarations.enumerated()
            where declaration.isLocal && declaration.kind == .class {
                if let superclass = declaration.inheritance.first {
                    localClasses[FilePosition(file: file, position: superclass.position)] = facts.declarations
                        .filter { $0.parent == index }
                }
            }
        }
        localSubclasses = uses.compactMap { use in
            guard model.symbols[use.target].info.kind == .class, let file = model.records[use.location.record].file,
                let members = localClasses[FilePosition(file: file, position: use.location.position)]
            else {
                return nil
            }
            return LocalSubclass(superclass: use.target, user: use.user, members: members)
        }

        ships = model.symbols.map { symbol in
            symbol.definitions.isEmpty || symbol.definitions.contains { Self.ships(at: $0.location, files, model) }
        }
    }

    /// The associated types code names a type witness of that the compiler infers, each where a record compiling the
    /// code names it, which the store does not record.
    ///
    /// The name is a member's written on a type, after a `.` or unqualified in the type's own code, that is an associated
    /// type's of a first-party protocol. Where it names a type witness the compiler infers, the store records nothing
    /// at it in another module than the conformance's, and in that module a typealias no record defines; it records the
    /// declaration of the name where it names any other. The associated types it may name are those of the name of each
    /// protocol the type conforms to, where the source shows the type, and else every one of the name.
    private static func typeWitnessNames(
        _ model: StoreModel, _ files: [FileFacts], _ compiledClauses: [[Bool]], _ types: WrittenTypes
    ) -> [(target: SymbolID, location: StoreModel.Location)] {
        var associatedTypes: [String: [SymbolID]] = [:]
        for member in model.associatedTypes().values.joined().sorted() {
            associatedTypes[model.symbols[member].info.name, default: []].append(member)
        }
        guard !associatedTypes.isEmpty else {
            return []
        }
        var declaredNames: [StoreModel.Location: Set<String>] = [:]
        let references =
            model.uses.lazy.map { ($0.target, $0.location) }
            + model.unattributedReferences.lazy.map { ($0.target, $0.location) }
        for (target, location) in references {
            let info = model.symbols[target].info
            let isInferredWitness =
                info.kind == .typealias && info.subkind == .none && model.symbols[target].definingModules.isEmpty
            if associatedTypes[info.name] != nil, !isInferredWitness {
                declaredNames[location, default: []].insert(info.name)
            }
        }
        var recordsOfFile: [FileID: [RecordID]] = [:]
        for (id, record) in model.records.enumerated() {
            if let file = record.file {
                recordsOfFile[file, default: []].append(id)
            }
        }
        let conformances = Conformances(model)
        var named: [(target: SymbolID, location: StoreModel.Location)] = []
        for (file, facts) in files.enumerated() {
            for member in facts.memberNames {
                guard let candidates = associatedTypes[member.name],
                    facts.innermostClause(containing: member.position).map({ compiledClauses[file][$0] }) ?? true
                else {
                    continue
                }
                let targets =
                    types.declarers(of: member, in: file).known.map { declarers in
                        let protocols = Set(declarers.flatMap(conformances.protocols(of:)))
                        return candidates.filter { model.symbols[$0].parent.map(protocols.contains) == true }
                    } ?? candidates
                for record in recordsOfFile[file, default: []] {
                    let location = StoreModel.Location(
                        record: record, line: member.position.line, column: member.position.column)
                    if declaredNames[location]?.contains(member.name) != true {
                        named += targets.map { ($0, location) }
                    }
                }
            }
        }
        return named
    }

    /// Where a reference no relation attributes is written, as the declaration whose code it is in: the innermost
    /// around it that is not local, as the store attributes what a local declaration's code refers to to the
    /// declaration around it.
    private enum Site {
        /// In a declaration that holds this symbol.
        case declaration(SymbolID)
        /// In a declaration that holds no symbol.
        case declarationWithoutSymbol
        /// Outside every declaration but local ones, or in a file outside the first-party ones.
        case outsideDeclarations

        /// - Parameter definedAt: The symbol the location's record defines at each declaration of its file.
        init(of location: StoreModel.Location, _ model: StoreModel, _ files: [FileFacts], _ definedAt: [Int: SymbolID])
        {
            guard let file = model.records[location.record].file else {
                self = .outsideDeclarations
                return
            }
            let declarations = files[file].declarations
            var declaration = files[file].innermostDeclaration(containing: location.position)
            while let index = declaration, declarations[index].isLocal {
                declaration = declarations[index].parent
            }
            self = declaration.map { definedAt[$0].map(Site.declaration) ?? .declarationWithoutSymbol }
                ?? .outsideDeclarations
        }
    }

    /// Each definition of `symbol` a file writes, with the declaration it is written as.
    func writtenDefinitions(of symbol: SymbolID) -> Zip2Sequence<[StoreModel.Definition], [Declaration]> {
        zip(model.symbols[symbol].definitions.filter { !$0.isImplicit }, declarations[symbol])
    }

    /// Whether a build without `debugFlag` may compile the code at `location`.
    func ships(at location: StoreModel.Location) -> Bool {
        Self.ships(at: location, files, model)
    }

    private static func ships(at location: StoreModel.Location, _ files: [FileFacts], _ model: StoreModel) -> Bool {
        guard let file = model.records[location.record].file else {
            return true
        }
        let facts = files[file]
        return !facts.isLeftOut(without: debugFlag, in: facts.innermostClause(containing: location.position))
    }

    /// Whether this store compiled the code written in `clause` of `file`, or outside every clause when it is `nil`.
    func isCompiled(_ clause: Int?, in file: FileID) -> Bool {
        clause.map { compiledClauses[file][$0] } ?? true
    }

    /// Whether this store compiled the code written at `position` in `file`.
    func isCompiled(at position: Position, in file: FileID) -> Bool {
        isCompiled(files[file].innermostClause(containing: position), in: file)
    }

    /// For each module, the names written in the clauses this store did not compile, of those `including` takes, in
    /// the files whose code can refer to the module's declarations: those of the module and of each module that
    /// depends on it, and those that import it, or a module that depends on it, in a clause this store did not compile.
    /// Each name with the clauses that write it.
    func namesInUncompiledClauses(including: (FileID, Int) -> Bool) -> [[String: Set<ClauseID>]] {
        var fileModules = [Set<ModuleID>](repeating: [], count: files.count)
        for record in model.records {
            if let file = record.file {
                fileModules[file].formUnion(record.modules)
            }
        }
        let moduleIDs = Dictionary(uniqueKeysWithValues: model.modules.enumerated().map { ($1, $0) })
        var names = [[String: Set<ClauseID>]](repeating: [:], count: model.modules.count)
        for (file, facts) in files.enumerated() {
            var written: [String: Set<ClauseID>] = [:]
            for clause in compiledClauses[file].indices
            where !compiledClauses[file][clause] && including(file, clause) {
                for name in facts.clauses[clause].names {
                    written[name, default: []].insert(ClauseID(file: file, index: clause))
                }
            }
            guard !written.isEmpty else {
                continue
            }
            let imported = facts.imports.filter { !isCompiled($0.clause, in: file) }
                .compactMap { moduleIDs[$0.path[0]] }
            var visible = fileModules[file].union(imported)
            var pending = Array(visible)
            while let module = pending.popLast() {
                for dependency in model.dependencies[module] where visible.insert(dependency).inserted {
                    pending.append(dependency)
                }
            }
            for module in visible {
                names[module].merge(written) { $0.union($1) }
            }
        }
        return names
    }

    /// Where each clause this store compiled starts.
    var compiledClausePlaces: Set<PathPosition> {
        Set(
            files.indices.flatMap { file in
                compiledClauses[file].indices.filter { compiledClauses[file][$0] }.map {
                    place(of: ClauseID(file: file, index: $0))
                }
            })
    }

    /// Where a clause starts: its `#if`, `#elseif` or `#else`.
    func place(of clause: ClauseID) -> PathPosition {
        PathPosition(path: model.files[clause.file].path, files[clause.file].clauses[clause.index].range.lowerBound)
    }
}

/// An `#if` clause of a first-party file.
struct ClauseID: Hashable {
    let file: FileID
    /// By index in the file's clauses.
    let index: Int
}

extension StoreModel.Location {
    var position: Position {
        Position(line: line, column: column)
    }
}

extension IndexSymbol {
    /// Whether a file's facts hold a declaration for a definition of this symbol: they hold a parameter with the
    /// declaration it belongs to, and no generic parameter.
    fileprivate var hasDeclaration: Bool {
        kind != .parameter && subkind != .swiftGenericTypeParam
    }
}
