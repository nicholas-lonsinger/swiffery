import IndexStoreReader
import SourceFacts

/// The first-party code as an index store and the files it compiled record it, joined by position.
///
/// Each definition the compiler did not write is joined to the declaration its file writes where the store places
/// it. Only parameters and generic parameters have no declaration of their own in a file's facts; any other
/// definition without one means the file changed after the build that wrote the store, and fails the join.
///
/// A declaration with no definition where it is written is not compiled as a declaration in this build: it is in an
/// inactive `#if` clause, is local to a body, is an operator or an empty extension, or a macro's expansion replaced it.
/// It holds no symbol, so neither an ignore directive on it nor a reference written in it that the store attributes to
/// no declaration, as an empty extension's reference to its type, keeps anything alive. The store attributes the
/// references written in a local declaration to the declaration around it, and records none in the other kinds.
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
    /// declaration holds a symbol in the same record, as that declaration's use.
    let uses: [StoreModel.Use]
    /// The references no relation attributes that are written outside every declaration — top-level code, or a
    /// freestanding macro's arguments at file scope — or in a file outside the first-party ones.
    let unattributedReferences: [StoreModel.UnattributedReference]
    /// For each symbol, whether a build without `debugFlag` compiles it: it is outside the analyzed code, or one of its
    /// definitions is written where such a build compiles code.
    let ships: [Bool]

    /// - Throws: `ScanError` when a file does not declare what the store defines in it.
    init(model: StoreModel, files: [FileFacts]) throws {
        self.model = model
        self.files = files
        let declarationsByName = files.map { facts in
            Dictionary(
                facts.declarations.indices.map { (facts.declarations[$0].namePosition, $0) },
                uniquingKeysWith: { first, _ in first })
        }

        var declarations = [[Declaration]](repeating: [], count: model.symbols.count)
        // For each record, the symbol it defines at each declaration of its file.
        var definedAt = [[Int: SymbolID]](repeating: [:], count: model.records.count)
        for (id, symbol) in model.symbols.enumerated() where symbol.info.hasDeclaration {
            for definition in symbol.definitions where !definition.isImplicit {
                let location = definition.location
                guard let index = declarationsByName[definition.file][location.position] else {
                    throw ScanError(
                        "\(model.files[definition.file].path):\(location.line):\(location.column): the file declares "
                            + "no '\(symbol.info.name)' where the index store defines it; it changed after the build "
                            + "that wrote the store")
                }
                declarations[id].append(files[definition.file].declarations[index])
                definedAt[location.record][index] = id
            }
        }
        self.declarations = declarations

        var uses = model.uses
        var unattributedReferences: [StoreModel.UnattributedReference] = []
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
        self.uses = uses
        self.unattributedReferences = unattributedReferences

        ships = model.symbols.map { symbol in
            symbol.definitions.isEmpty || symbol.definitions.contains { Self.ships(at: $0.location, files, model) }
        }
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

    /// Whether a build without `debugFlag` compiles the code at `location`, or may compile other code in its place:
    /// a store records one build, so what an `#else` of `#if DEBUG` uses is unknown.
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
