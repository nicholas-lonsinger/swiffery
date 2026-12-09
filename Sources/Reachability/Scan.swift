import IndexStoreReader
import ResourceReferences
import SourceFacts

extension Verdicts {
    /// What one index store and the first-party files it compiled show of each declaration the report can list, each
    /// parameter whose function's body is judged, each import, each `public` and `open` with the rules that keep them,
    /// and each `// swiffery:ignore` directive, with the `// swiffery:` directives that are malformed or written where
    /// nothing takes them, the first-party resource files, and class names in them, the scan cannot read, the digest
    /// of each file it read, and the first-party Swift files under the root the store did not compile.
    ///
    /// - Parameter testModules: Modules to treat as tests besides those the store shows to be; a name the store has no
    ///   module of is kept for the report to refuse.
    /// - Throws: `ScanError` when no file the store compiles is under the root, whether a compiled file is first-party
    ///   cannot be read, a first-party file cannot be read, or a file does not declare what the store defines in it.
    public init(scanning contents: IndexStoreContents, tree: SourceTree, testModules: Set<String> = []) async throws {
        let store = try StoreModel(store: contents, tree: tree)
        let matchedTestModules = Dictionary(uniqueKeysWithValues: testModules.map { ($0, store.modules.contains($0)) })
        let sources = try await SourceParsing.parse(store.files)
        let loading = Loading(store, try await Sources(store, sources.map(\.facts)))
        let codebase = try Codebase(model: store, files: sources.map(\.facts), loading: loading)
        let model = codebase.model
        let compiled = model.files.map(\.path)
        let walked = tree.walk(compiled: compiled) { SwiftFiles.isSwift($0) || ResourceFormat(fileName: $0) != nil }
        let resources = ResourceFile.read(walked)
        let imports = ImportUse(codebase: codebase, loading: loading)

        var graph = RetentionGraph(ships: codebase.ships)
        Rules.references(codebase, into: &graph)
        Rules.membership(model, into: &graph)
        Rules.overridesAndWitnesses(codebase, into: &graph)
        Rules.inferringWitnesses(codebase, into: &graph)
        Rules.superclassInitializers(codebase, into: &graph)
        Rules.deinitializersAndAccessors(model, into: &graph)
        Rules.objcMembers(codebase, into: &graph)
        Rules.attributeMembers(codebase, into: &graph)
        Rules.firstValues(codebase, into: &graph)
        Rules.caseIterableCases(model, into: &graph)
        Rules.rawValueCases(model, into: &graph)
        Rules.synthesizedCoding(codebase, into: &graph)
        Rules.discoveredProperties(codebase, into: &graph)

        let entryPointTypes = Rules.entryPointTypes(codebase)
        let entryPoints = entryPointTypes + Rules.classesNamed(by: resources, codebase)
        let tests = Rules.testDeclarations(model)
        let testModules = model.testModules(
            definingTests: Set(tests.flatMap { model.records[$0.location.record].modules }),
            named: Set(model.modules.indices.filter { testModules.contains(model.modules[$0]) }),
            programs: Rules.programs(codebase, entryPoints: entryPoints))
        let roots = Rules.topLevelCode(codebase) + entryPoints + Rules.discoveredTypes(codebase) + tests
        let ignores = codebase.ignores
        let ignoredRoots = Rules.ignoredDeclarations(codebase, ignores)

        let listing = Listing(codebase: codebase, testModules: testModules)
        let traversals = listing.traversals(graph)
        let parameters = UnusedParameters(codebase, namedInUncompiledCode: listing.namedAnywhere)
        let publicAccess = PublicAccess(
            codebase, namedInUncompiledCode: listing.namedAnywhere, entryPoints: entryPointTypes, imports: imports)
        let judgedIgnores = zip(ignores, ignoredRoots).filter(\.0.coversCompiledCode)
        let placing = Placing(listing.declarations, paths: model.files.map(\.path))
        let judged = placing.judge(
            traversals, roots: roots.map(listing.root),
            ignores: judgedIgnores.map { (listing.site(of: $0.directive, in: $0.file), $1.map(listing.root)) },
            subject: codebase.subject(of:), enclosingType: model.enclosingType(of:), clausePlace: codebase.place(of:))
        // A function is used while its place is kept: what keeps another declaration there alive, as another module's
        // copy of its file's, keeps its code compiled.
        let values = DeclarationValues(judged.verdicts, rules: judged.rules, given: codebase.compiledClausePlaces)
        func used(raisedBy raises: Raises) -> (SymbolID) -> Bool {
            let isAlive = values.isAliveAnywhere(raisedBy: raises)
            return { placing.place(of: $0).map(isAlive) ?? true }
        }
        let parametersWithoutDirectives = parameters.verdicts(used: used(raisedBy: Raises()), ignores: [])
        let importsWithoutDirectives = listing.importVerdicts(imports.verdicts, ignores: [])
        var ignored = judged.ignored
        for (ignore, _) in judgedIgnores {
            let site = listing.site(of: ignore.directive, in: ignore.file)
            let parameters = parameters.verdicts(used: used(raisedBy: judged.ignored[site]!), ignores: [ignore])
            let imports = listing.importVerdicts(imports.verdicts, ignores: [ignore])
            ignored[site]!.needs = Needs(
                parameters: parameters.raised(over: parametersWithoutDirectives),
                imports: imports.raised(over: importsWithoutDirectives))
        }
        let usedWithDirectives = used(raisedBy: judged.directives)
        let parametersWithIgnores = parameters.verdicts(used: usedWithDirectives, ignores: ignores)
        let importsWithIgnores = listing.importVerdicts(imports.verdicts, ignores: ignores)
        var directives = judged.directives
        directives.needs = Needs(
            parameters: parametersWithIgnores.raised(over: parametersWithoutDirectives),
            imports: importsWithIgnores.raised(over: importsWithoutDirectives))
        var exempted = parameters.nameRaises(used: usedWithDirectives).mapValues { Needs(parameters: $0) }
        for (site, raised) in listing.importDirectiveRaises(imports.verdicts) {
            exempted[site] = Needs(imports: raised)
        }
        let publicKeywords = publicAccess.verdicts(
            listed: Set(judged.verdicts.keys),
            ignores: Dictionary(
                uniqueKeysWithValues: ignores.map { (listing.site(of: $0.directive, in: $0.file), $0) }))
        var digests = Dictionary(uniqueKeysWithValues: zip(model.files.map(\.path), sources.map(\.digest)))
        for resource in resources {
            digests[resource.path] = resource.digest
        }
        self.init(
            digests: digests,
            compiledClauses: codebase.compiledClausePlaces,
            declarations: judged.verdicts,
            declarationRules: judged.rules,
            needs: Needs(parameters: parametersWithoutDirectives, imports: importsWithoutDirectives),
            directives: directives,
            ignored: ignored,
            exempted: exempted,
            publicKeywords: publicKeywords.simplified(),
            notes: Set(listing.malformedAndUnattachedDirectives() + resources.flatMap(\.notes)),
            testModules: matchedTestModules,
            uncompiledSwiftFiles: SwiftFiles.uncompiled(in: walked, compiled: Set(compiled)))
    }
}

extension Dictionary {
    /// What these needs are where they are above `unraised`'s.
    fileprivate func raised<Unshown>(over unraised: Self) -> Self where Value == Need<Unshown> {
        filter { unraised[$0.key] != $0.value }
    }
}

/// The store's declarations as the verdict pipeline takes them, and its directives and imports as the report names
/// them.
private struct Listing {
    private let codebase: Codebase
    private let testModules: Set<ModuleID>
    /// What the names in the clauses this store did not compile may refer to, each with the clauses that name it: those
    /// a build without `DEBUG` may compile outside the test modules, and all of them.
    private let namedWhereShipping: [SymbolID: Set<ClauseID>]
    let namedAnywhere: [SymbolID: Set<ClauseID>]

    init(codebase: Codebase, testModules: Set<ModuleID>) {
        self.codebase = codebase
        self.testModules = testModules
        let model = codebase.model
        let productionFiles = Set(
            model.records.filter { !$0.modules.allSatisfy(testModules.contains) }.compactMap(\.file))
        let files = codebase.files
        namedWhereShipping = Rules.namedDeclarations(
            model,
            codebase.namesInUncompiledClauses { file, clause in
                productionFiles.contains(file) && !files[file].isLeftOut(without: Codebase.debugFlag, in: clause)
            })
        namedAnywhere = Rules.namedDeclarations(model, codebase.namesInUncompiledClauses { _, _ in true })
    }

    /// Every traversal of `graph`, from the declarations outside the analyzed code and what code this store did not
    /// compile may name.
    func traversals(_ graph: RetentionGraph) -> Traversals {
        let model = codebase.model
        return Traversals(
            graph: graph, outside: model.symbols.indices.filter { !model.symbols[$0].isDefined },
            namedWhereShipping: namedWhereShipping, namedAnywhere: namedAnywhere)
    }

    /// A root as the traversals take it: production code when it is outside the test modules, and a build without
    /// `DEBUG` may compile the code that makes it a root.
    func root(_ root: Rules.Root) -> Traversals.Root {
        Traversals.Root(
            symbol: root.symbol,
            isProduction: !codebase.model.records[root.location.record].modules.allSatisfy(testModules.contains)
                && codebase.ships(at: root.location))
    }

    /// Each symbol's declaration as `Placing` takes it: what the report lists is a kind a user can delete on its own,
    /// and an accessor, a deinitializer, a parameter and a generic parameter are parts of their declarations.
    var declarations: [Placing.Declaration] {
        let model = codebase.model
        return model.symbols.map { symbol in
            let info = symbol.info
            let isPart =
                symbol.isAccessor || [.destructor, .parameter].contains(info.kind)
                || info.subkind == .swiftGenericTypeParam
            return Placing.Declaration(
                definitions: symbol.definitions.map { definition in
                    Placing.Declaration.Definition(
                        place: FilePosition(definition), isImplicit: definition.isImplicit,
                        ships: codebase.ships(at: definition.location))
                },
                isListable: info.reportedKind != nil && !symbol.isAccessor,
                whole: isPart ? symbol.parent : nil,
                isInTestModules: symbol.definitions.allSatisfy {
                    model.records[$0.location.record].modules.allSatisfy(testModules.contains)
                }, usr: info.usr)
        }
    }

    /// Each malformed and unattached directive.
    func malformedAndUnattachedDirectives() -> [Note] {
        var notes: [Note] = []
        for (file, facts) in codebase.files.enumerated() {
            for directive in facts.directives {
                let kind: Note.Kind
                switch directive.effect {
                case .unattached:
                    kind = .unattachedDirective
                case .malformed, .missingParameters:
                    kind = .malformedDirective
                case .file, .declarations, .import, .parameters:
                    continue
                }
                let place = site(of: directive, in: file).place
                notes.append(
                    Note(
                        kind: kind, path: place.path,
                        place: .position(line: place.position.line, column: place.position.column),
                        subject: directive.text))
            }
        }
        return notes
    }

    /// What the store shows of each import it compiled: one it judges unused is unneeded, one it would but for code no
    /// compilation compiled is undecided, and one it would but for code of its file whose needs it does not show is
    /// unshown, unless one of `ignores` covers it, which makes it needed; one it judges used is needed; any other it
    /// does not judge.
    func importVerdicts(
        _ verdicts: [ImportUse.Site: ImportUse.Verdict], ignores: [Ignore]
    ) -> [PathPosition: ImportNeed] {
        let ignores = Dictionary(grouping: ignores, by: \.file)
        var needs: [PathPosition: ImportNeed] = [:]
        for (site, verdict) in verdicts {
            let imported = codebase.files[site.file].imports[site.index]
            let isIgnored = ignores[site.file]?.contains(where: { $0.covers(imported.range.lowerBound) }) == true
            let subject = "import of '\(imported.path[0])'"
            let need: ImportNeed
            switch verdict {
            case .notJudged(.notCompiled):
                continue
            case .used:
                need = .needed
            case .unused where isIgnored, .undecided where isIgnored, .unshown where isIgnored:
                need = .needed
            case .unused:
                need = .unneeded(subject)
            case .undecided(let clauses):
                need = .undecided(subject: subject, by: Set(clauses.map(codebase.place(of:))))
            case .unshown:
                need = .unshown(subject, UnshownImport())
            case .reexport, .notJudged:
                need = .notJudged
            }
            needs[place(of: site)] = need
        }
        return needs
    }

    /// For each ignore directive on an import this store compiled, what it raises of what the store shows: the import
    /// is needed.
    func importDirectiveRaises(
        _ verdicts: [ImportUse.Site: ImportUse.Verdict]
    ) -> [IgnoreSite: [PathPosition: ImportNeed]] {
        var raises: [IgnoreSite: [PathPosition: ImportNeed]] = [:]
        for (file, facts) in codebase.files.enumerated() {
            for directive in facts.directives {
                guard case .import(let index) = directive.effect else {
                    continue
                }
                let site = ImportUse.Site(file: file, index: index)
                if verdicts[site] != .notJudged(.notCompiled) {
                    raises[self.site(of: directive, in: file)] = [place(of: site): .needed]
                }
            }
        }
        return raises
    }

    /// Where an import is written: at its first token.
    private func place(of site: ImportUse.Site) -> PathPosition {
        pathPosition(
            FilePosition(file: site.file, position: codebase.files[site.file].imports[site.index].range.lowerBound))
    }

    /// Where a directive of `file` is, with its text.
    func site(of directive: Directive, in file: FileID) -> IgnoreSite {
        IgnoreSite(
            place: pathPosition(FilePosition(file: file, position: directive.position)), subject: directive.text)
    }

    func pathPosition(_ place: FilePosition) -> PathPosition {
        PathPosition(path: codebase.model.files[place.file].path, place.position)
    }
}

extension Codebase {
    /// What a finding calls a declaration: its kind, as the source writes it where the store's kind covers several,
    /// and its name; an extension by the type it extends as written.
    func subject(of symbol: SymbolID) -> String {
        let info = model.symbols[symbol].info
        if info.kind == .extension, let declaration = declarations[symbol].first {
            return "extension '\(declaration.name)'"
        }
        let kind = declarations[symbol].contains { $0.kind == .actor } ? "actor" : info.reportedKind!
        return "\(kind) '\(info.name)'"
    }
}

extension IndexSymbol {
    /// What a finding calls a declaration of this symbol's kind; `nil` for a kind a user cannot delete on its own, or
    /// that lives with its owner.
    fileprivate var reportedKind: String? {
        let isOperator = [.swiftPrefixOperator, .swiftPostfixOperator, .swiftInfixOperator].contains(subkind)
        let isSubscript = subkind == .swiftSubscript
        switch kind {
        case .class: return "class"
        case .struct: return "struct"
        case .enum: return "enum"
        case .protocol: return "protocol"
        case .typealias where subkind == .swiftAssociatedType: return "associated type"
        case .typealias where subkind != .swiftGenericTypeParam: return "typealias"
        case .function: return isOperator ? "operator" : "function"
        case .variable: return "global variable"
        case .instanceMethod: return "instance method"
        case .classMethod: return isOperator ? "operator" : "class method"
        case .staticMethod: return isOperator ? "operator" : "static method"
        case .instanceProperty: return isSubscript ? "subscript" : "instance property"
        case .classProperty: return isSubscript ? "class subscript" : "class property"
        case .staticProperty: return isSubscript ? "static subscript" : "static property"
        case .enumConstant: return "enum case"
        case .constructor: return "initializer"
        case .macro: return "macro"
        default: return nil
        }
    }
}
