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
    /// Every use the store attributes to a declaration, and each reference it attributes to none whose innermost
    /// declaration holds a symbol in the same record, as that declaration's use. A use of a type witness the compiler
    /// infers is also a use of each associated type it may be of, which the code naming it needs to compile.
    let uses: [StoreModel.Use]
    /// The references no relation attributes that are written outside every declaration — top-level code, or a
    /// freestanding macro's arguments at file scope — or in a file outside the first-party ones; one to a type witness
    /// the compiler infers also as one to each associated type it may be of, as in `uses`.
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

        var uses = model.uses
        var unattributedReferences: [StoreModel.Reference] = []
        for reference in model.unattributedReferences {
            let location = reference.location
            switch Site(of: location, model, files, definedAt[location.record]) {
            case .declaration(let user):
                uses.append(StoreModel.Use(user: user, target: reference.target, location: location))
            case .declarationWithoutSymbol:
                break
            case .outsideDeclarations:
                unattributedReferences.append(reference)
            }
        }
        let inferred = model.inferredTypeWitnesses()
        uses.append(
            contentsOf: uses.flatMap { use in
                inferred[use.target, default: []].map {
                    StoreModel.Use(user: use.user, target: $0, location: use.location)
                }
            })
        unattributedReferences.append(
            contentsOf: unattributedReferences.flatMap { reference in
                inferred[reference.target, default: []].map {
                    StoreModel.Reference(target: $0, location: reference.location)
                }
            })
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
    }

    /// Where a reference the store attributes to no declaration is written.
    private enum Site {
        /// In a declaration that holds this symbol, the innermost around it.
        case declaration(SymbolID)
        /// In a declaration that holds no symbol.
        case declarationWithoutSymbol
        /// Outside every declaration, or in a file outside the first-party ones.
        case outsideDeclarations

        /// - Parameter definedAt: The symbol the location's record defines at each declaration of its file.
        init(of location: StoreModel.Location, _ model: StoreModel, _ files: [FileFacts], _ definedAt: [Int: SymbolID])
        {
            guard let file = model.records[location.record].file,
                let declaration = files[file].innermostDeclaration(containing: location.position)
            else {
                self = .outsideDeclarations
                return
            }
            self = definedAt[declaration].map(Site.declaration) ?? .declarationWithoutSymbol
        }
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
