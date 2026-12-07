import IndexStoreReader
import SourceFacts

extension Verdicts {
    /// What one index store and the first-party files it compiled show of each declaration the report can list, each
    /// parameter whose function's body is judged, each import, each `public` and `open` with the rules that keep them,
    /// and each `// swiffery:ignore` directive, with the `// swiffery:` directives that are malformed or written where
    /// nothing takes them, the first-party resource files, and class names in them, the scan cannot read, and the
    /// digest of each file it read.
    ///
    /// - Parameter testModules: Modules to treat as tests besides those the store shows to be.
    /// - Throws: `ScanError` when no file the store compiles is under the root, a name in `testModules` is no module
    ///   of the store, whether a compiled file is first-party cannot be read, a first-party file cannot be read, or a
    ///   file does not declare what the store defines in it.
    public init(scanning contents: IndexStoreContents, tree: SourceTree, testModules: Set<String> = []) async throws {
        let store = try StoreModel(store: contents, tree: tree)
        let unknown = testModules.subtracting(store.modules)
        guard unknown.isEmpty else {
            throw ScanError(
                "the index store has no module named \(unknown.sorted().joined(separator: ", "))")
        }
        let sources = try await SourceParsing.parse(store.files)
        let loading = Loading(store, try await Sources(store, sources.map(\.facts)))
        let codebase = try Codebase(model: store, files: sources.map(\.facts), loading: loading)
        let model = codebase.model
        let resources = ResourceFile.read(in: tree, compiled: model.files.map(\.path))
        let imports = ImportUse(codebase: codebase, loading: loading)

        var graph = RetentionGraph(ships: codebase.ships)
        Rules.references(codebase, into: &graph)
        Rules.membership(model, into: &graph)
        Rules.overridesAndWitnesses(codebase, into: &graph)
        Rules.superclassInitializers(codebase, into: &graph)
        Rules.deinitializersAndAccessors(model, into: &graph)
        Rules.objcMembers(codebase, into: &graph)
        Rules.attributeCalledMembers(codebase, into: &graph)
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

        let traversals = Traversals(graph: graph, codebase: codebase, testModules: testModules)
        let listing = Listing(codebase: codebase, testModules: testModules)
        let parameters = UnusedParameters(codebase, namedInUncompiledCode: traversals.namedAnywhere)
        let publicAccess = PublicAccess(
            codebase, namedInUncompiledCode: traversals.namedAnywhere, entryPoints: entryPointTypes, imports: imports)
        let liveness = traversals.liveness(from: roots + ignoredRoots.joined())
        var withoutIgnores = traversals.liveness(from: roots)
        let sectionsWithoutIgnores = listing.sections(withoutIgnores)
        let parametersWithoutDirectives = parameters.reported(
            reached: withoutIgnores.anywhere, ignores: [], honouringNames: false)
        let declarations = listing.verdicts(liveness)
        let publicKeywords = publicAccess.verdicts(
            listed: Set(declarations.keys),
            ignores: Dictionary(
                uniqueKeysWithValues: ignores.map { (listing.site(of: $0.directive, in: $0.file), $0) }))
        var ignoreVerdicts = listing.importIgnoreVerdicts(imports.verdicts)
        for (ignore, roots) in zip(ignores, ignoredRoots) where ignore.coversCompiledCode {
            let marks = traversals.keepAlive(from: roots, in: &withoutIgnores)
            let changesReport =
                listing.coversUnusedImport(ignore, imports.verdicts)
                || listing.changesSections(from: sectionsWithoutIgnores, marked: marks, in: withoutIgnores)
                || parameters.reported(reached: withoutIgnores.anywhere, ignores: [ignore], honouringNames: false)
                    != parametersWithoutDirectives
            withoutIgnores.unmark(marks)
            ignoreVerdicts[listing.site(of: ignore.directive, in: ignore.file)] =
                changesReport ? .needed : .superfluous
        }
        ignoreVerdicts.merge(parameters.nameVerdicts(reached: liveness.anywhere, ignores: ignores)) { $1 }
        var digests = Dictionary(uniqueKeysWithValues: zip(model.files.map(\.path), sources.map(\.digest)))
        for resource in resources {
            digests[resource.path] = resource.digest
        }
        self.init(
            digests: digests,
            compiledClauses: codebase.compiledClausePlaces,
            declarations: declarations,
            declarationRules: listing.rules(for: graph.rules(for: .compiling), liveness),
            parameters: parameters.verdicts(reached: liveness.anywhere, ignores: ignores),
            imports: listing.importVerdicts(imports.verdicts, ignores: ignores),
            publicKeywords: publicKeywords.simplified(),
            ignores: ignoreVerdicts,
            notes: Set(listing.malformedAndUnattachedDirectives() + resources.flatMap(\.notes)))
    }
}

/// What the scan's traversals keep alive, in each build a verdict is about.
private struct Liveness {
    /// In a build without `DEBUG`: what the compiled code that ships uses, from the roots that are not tests, and what
    /// code this store did not compile may use that such a build may compile outside the test modules.
    var shipping: AlivenessView
    /// In this store's build: what compiled code keeps alive from every root, and what code this store did not compile
    /// may keep alive.
    var anywhere: AlivenessView
}

/// The retention graph, and the roots that every traversal of it starts from.
private struct Traversals {
    private let graph: RetentionGraph
    private let codebase: Codebase
    private let testModules: Set<ModuleID>
    /// The declarations outside the analyzed code, alive whatever uses them.
    private let outside: [SymbolID]
    /// What the names in the clauses this store did not compile may refer to, each with the clauses that name it: those
    /// a build without `DEBUG` may compile outside the test modules, and all of them.
    private let namedWhereShipping: [SymbolID: Set<ClauseID>]
    let namedAnywhere: [SymbolID: Set<ClauseID>]

    init(graph: RetentionGraph, codebase: Codebase, testModules: Set<ModuleID>) {
        self.graph = graph
        self.codebase = codebase
        self.testModules = testModules
        let model = codebase.model
        outside = model.symbols.indices.filter { !model.symbols[$0].isDefined }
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

    func liveness(from roots: [Rules.Root]) -> Liveness {
        let count = codebase.model.symbols.count
        var liveness = Liveness(shipping: AlivenessView(count: count), anywhere: AlivenessView(count: count))
        let production = outside + roots.filter(isProduction).map(\.symbol)
        let all = outside + roots.map(\.symbol)
        graph.raise(production.lazy.map { ($0, .alive) }, in: &liveness.shipping, onlyWhatShips: true)
        graph.raise(
            namedWhereShipping.lazy.map { ($0, .undecided(by: $1)) }, in: &liveness.shipping, onlyWhatShips: true)
        graph.raise(all.lazy.map { ($0, .alive) }, in: &liveness.anywhere, onlyWhatShips: false)
        graph.raise(namedAnywhere.lazy.map { ($0, .undecided(by: $1)) }, in: &liveness.anywhere, onlyWhatShips: false)
        return liveness
    }

    /// Raises in `liveness` what `roots` keep alive besides, and returns what it raised in each view.
    func keepAlive(from roots: [Rules.Root], in liveness: inout Liveness) -> Liveness.Marks {
        let production = roots.filter(isProduction).map { ($0.symbol, Aliveness<ClauseID>.alive) }
        let all = roots.map { ($0.symbol, Aliveness<ClauseID>.alive) }
        return Liveness.Marks(
            shipping: graph.raise(production, in: &liveness.shipping, onlyWhatShips: true),
            anywhere: graph.raise(all, in: &liveness.anywhere, onlyWhatShips: false))
    }

    /// Whether a root keeps what it roots alive in a build without `DEBUG`: it is outside the test modules, and such a
    /// build may compile the code that makes it a root.
    private func isProduction(_ root: Rules.Root) -> Bool {
        !codebase.model.records[root.location.record].modules.allSatisfy(testModules.contains)
            && codebase.ships(at: root.location)
    }
}

extension Liveness {
    /// What one traversal raised in each view, with what it was before.
    struct Marks {
        let shipping: [(symbol: SymbolID, previous: Aliveness<ClauseID>)]
        let anywhere: [(symbol: SymbolID, previous: Aliveness<ClauseID>)]

        var all: some Sequence<SymbolID> {
            [shipping, anywhere].joined().lazy.map(\.symbol)
        }
    }

    mutating func unmark(_ marks: Marks) {
        marks.shipping.reversed().forEach { shipping.restore($0.symbol, to: $0.previous) }
        marks.anywhere.reversed().forEach { anywhere.restore($0.symbol, to: $0.previous) }
    }
}

/// The declarations a report can list, by the place they are written; a file compiled into two modules defines a
/// declaration twice at one place.
private struct Listing {
    private let codebase: Codebase
    private let testModules: Set<ModuleID>
    /// Every declaration defined at each place, implicit ones included.
    private var declared: [FilePosition: [SymbolID]] = [:]
    /// The declarations at each place a finding can name.
    private var listed: [FilePosition: [SymbolID]] = [:]
    /// Whether what is written at each listed place is production code: a build without `DEBUG` may compile it, and a
    /// declaration there is outside the test modules.
    private var isProduction: [FilePosition: Bool] = [:]
    private let compiledClauses: Set<PathPosition>

    init(codebase: Codebase, testModules: Set<ModuleID>) {
        self.codebase = codebase
        self.testModules = testModules
        compiledClauses = codebase.compiledClausePlaces
        var ships: [FilePosition: Bool] = [:]
        for (id, symbol) in codebase.model.symbols.enumerated() {
            let isListed = symbol.info.reportedKind != nil && !symbol.isAccessor
            for definition in symbol.definitions {
                let place = FilePosition(definition)
                declared[place, default: []].append(id)
                if isListed, !definition.isImplicit {
                    listed[place, default: []].append(id)
                    ships[place] = codebase.ships(at: definition.location)
                }
            }
        }
        for (place, symbols) in listed {
            isProduction[place] = ships[place]! && !symbols.allSatisfy(isInTestModules)
        }
    }

    /// What `liveness` shows of the declarations at each listed place.
    func verdicts(_ liveness: Liveness) -> [PathPosition: DeclarationVerdict] {
        var verdicts: [PathPosition: DeclarationVerdict] = [:]
        verdicts.reserveCapacity(listed.count)
        for place in listed.keys {
            verdicts[pathPosition(place)] = verdict(of: place, liveness)
        }
        return verdicts
    }

    /// Each of `rules` that `liveness` leaves to bind, over the places of its declarations, in each view: whatever
    /// another build's verdicts keep alive, the code that makes the rule stays, and this build compiles it.
    ///
    /// In a view, a rule is left out where what it keeps is alive, and a keeper alive is left out of it. A rule is
    /// carried in a view only where each keeper's place holds what the keeper itself does: the declarations defined at
    /// one place — a file's in two modules, and those the compiler writes at a declaration's name — share its verdict,
    /// and one of them more alive than another keeps nothing for the other. In what ships, a rule holds only where this
    /// build ships its keepers' code: a keeper in a test module, or debug-only, leaves it out, as another build that
    /// ships the same declaration gives the rules of the code it ships.
    ///
    /// A place the report cannot list — an accessor, an extension, a deinitializer, a parameter, what a macro writes —
    /// is raised in each build by that build's own rules, from places it can list. One a view shows dead is carried
    /// only through the rules it is in: each that keeps it, joined with each that waits on it. One undecided is carried
    /// as itself, kept until the clauses it waits on are compiled.
    func rules(for rules: [RetentionGraph.Rule], _ liveness: Liveness) -> DeclarationRules {
        let places = codebase.model.symbols.map { symbol in
            (symbol.definitions.first { !$0.isImplicit } ?? symbol.definitions.first).map(FilePosition.init)
        }
        // What each view shows of a place: the verdict, or for a place the report cannot list, the declarations defined
        // there.
        var held: [FilePosition: (shipping: Aliveness<ClauseID>, anywhere: Aliveness<ClauseID>)] = [:]
        func holds(_ place: FilePosition) -> (shipping: Aliveness<ClauseID>, anywhere: Aliveness<ClauseID>) {
            if let values = held[place] {
                return values
            }
            let values = (
                isProduction[place] == false ? .dead : standing(of: place, in: liveness.shipping),
                standing(of: place, in: liveness.anywhere)
            )
            held[place] = values
            return values
        }

        var shipping = PlaceRules()
        var anywhere = PlaceRules()
        for rule in rules {
            guard let kept = places[rule.kept] else {
                continue
            }
            // The places of the keepers the view does not keep alive, if the rule is carried there.
            func keepers(
                in view: AlivenessView, _ value: (FilePosition) -> Aliveness<ClauseID>, onlyShipped: Bool
            ) -> Set<FilePosition>? {
                guard !view.isKeptAlive(rule.kept), value(kept) != .alive else {
                    return nil
                }
                var keepers = Set<FilePosition>()
                for keeper in rule.keepers where !view.isKeptAlive(keeper) {
                    // Every declaration outside the analyzed code, the only kind with no place, is alive.
                    let place = places[keeper]!
                    guard value(place) == view[keeper],
                        !onlyShipped || codebase.ships[keeper] && !isInTestModules(keeper)
                    else {
                        return nil
                    }
                    keepers.insert(place)
                }
                return keepers.contains(kept) ? nil : keepers
            }
            if let keepers = keepers(in: liveness.anywhere, { holds($0).anywhere }, onlyShipped: false) {
                anywhere.add(keepers, keeping: kept)
            }
            if rule.ships, codebase.ships[rule.kept],
                let keepers = keepers(in: liveness.shipping, { holds($0).shipping }, onlyShipped: true)
            {
                shipping.add(keepers, keeping: kept)
            }
        }

        func keepRules(_ rules: PlaceRules, _ value: (FilePosition) -> Aliveness<ClauseID>) -> KeepRules {
            var rules = rules
            let unlisted = rules.places.filter { listed[$0] == nil }
            for place in unlisted where value(place) == .dead {
                rules.composeAway(place)
            }
            let carried = rules.reading(Set(listed.keys))
            var untilCompiled: [Set<PathPosition>: Set<PathPosition>] = [:]
            for place in Set(carried.keys.joined()) where listed[place] == nil {
                if let clauses = value(place).clauses {
                    untilCompiled[Set(clauses.map(codebase.place(of:))), default: []].insert(pathPosition(place))
                }
            }
            return KeepRules(
                rules: Dictionary(
                    carried.map { (Set($0.key.map(pathPosition)), Set($0.value.map(pathPosition))) },
                    uniquingKeysWith: { $0.union($1) }),
                untilCompiled: untilCompiled)
        }
        return DeclarationRules(
            shipping: keepRules(shipping) { holds($0).shipping }, anywhere: keepRules(anywhere) { holds($0).anywhere })
    }

    /// The section each listed place belongs in, before a listed type stands for its members; a place that belongs in
    /// none is left out.
    func sections(_ liveness: Liveness) -> [FilePosition: Finding.Kind] {
        listed.keys.reduce(into: [:]) { sections, place in
            sections[place] = section(of: place, liveness)
        }
    }

    private func section(of place: FilePosition, _ liveness: Liveness) -> Finding.Kind? {
        verdict(of: place, liveness).section(given: compiledClauses)
    }

    /// How alive `view` shows the declarations defined at a place to be together: the most any of them is.
    private func standing(of place: FilePosition, in view: AlivenessView) -> Aliveness<ClauseID> {
        let declarations = declared[place]!
        if declarations.contains(where: view.isKeptAlive) {
            return .alive
        }
        let clauses = declarations.compactMap { view[$0].clauses }
        return clauses.isEmpty ? .dead : .undecided(by: clauses.reduce(into: []) { $0.formUnion($1) })
    }

    /// What `liveness` shows of the declarations at a listed place.
    ///
    /// Production code is used when what ships keeps a declaration there alive; else used only by tests or debug-only
    /// code when something compiled keeps it alive, and unused otherwise, either undecided while code this store did
    /// not compile may raise it. Tests and debug-only code are used when something compiled keeps a declaration there
    /// alive, and else unused, undecided while code this store did not compile may keep it alive.
    private func verdict(of place: FilePosition, _ liveness: Liveness) -> DeclarationVerdict {
        let use: DeclarationVerdict.Use
        let mayUse: Set<ClauseID>
        let mayUseInTestsOrDebugCode: Set<ClauseID>
        let anywhere = standing(of: place, in: liveness.anywhere)
        if isProduction[place]! {
            let shipping = standing(of: place, in: liveness.shipping)
            if shipping == .alive {
                return .used
            }
            use = anywhere == .alive ? .usedOnlyByTestsOrDebugCode : .unused
            (mayUse, mayUseInTestsOrDebugCode) = (shipping.clauses ?? [], anywhere.clauses ?? [])
        } else {
            if anywhere == .alive {
                return .usedTestOrDebugCode
            }
            (use, mayUse, mayUseInTestsOrDebugCode) = (.unusedTestOrDebugCode, [], anywhere.clauses ?? [])
        }
        return .listed(
            use, mayUse: Set(mayUse.map(codebase.place(of:))),
            mayUseInTestsOrDebugCode: Set(mayUseInTestsOrDebugCode.map(codebase.place(of:))),
            subject: listed[place]!.map(codebase.subject(of:)).min()!, within: within(place))
    }

    /// The listed places of the types the declarations at a listed place are members of, directly or not.
    private func within(_ place: FilePosition) -> Set<PathPosition> {
        let model = codebase.model
        var types = Set<PathPosition>()
        for symbol in listed[place]! {
            for type in sequence(first: symbol, next: model.enclosingType(of:)).dropFirst() {
                for definition in model.symbols[type].definitions where !definition.isImplicit {
                    if listed[FilePosition(definition)] != nil {
                        types.insert(pathPosition(FilePosition(definition)))
                    }
                }
            }
        }
        return types
    }

    /// Whether raising `marks`, which turned the liveness `sections` was taken from into `liveness`, moves a listed
    /// place out of the section `sections` put it in.
    func changesSections(
        from sections: [FilePosition: Finding.Kind], marked marks: Liveness.Marks, in liveness: Liveness
    ) -> Bool {
        marks.all.contains { symbol in
            codebase.model.symbols[symbol].definitions.map(FilePosition.init).contains { place in
                listed[place] != nil && section(of: place, liveness) != sections[place]
            }
        }
    }

    private func isInTestModules(_ symbol: SymbolID) -> Bool {
        codebase.model.symbols[symbol].definitions.allSatisfy {
            codebase.model.records[$0.location.record].modules.allSatisfy(testModules.contains)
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

    /// What the store shows of each import it compiled: one it judges unused is unneeded, and one it would but for
    /// code no compilation compiled is undecided, unless an ignore directive covers it, which makes it needed; one it
    /// judges used is needed; any other it does not judge.
    func importVerdicts(_ verdicts: [ImportUse.Site: ImportUse.Verdict], ignores: [Ignore]) -> [PathPosition: Need] {
        var ignoredImports = Set<ImportUse.Site>()
        for (file, facts) in codebase.files.enumerated() {
            for directive in facts.directives {
                if case .import(let index) = directive.effect {
                    ignoredImports.insert(ImportUse.Site(file: file, index: index))
                }
            }
        }
        let ignores = Dictionary(grouping: ignores, by: \.file)
        var needs: [PathPosition: Need] = [:]
        for (site, verdict) in verdicts {
            let imported = codebase.files[site.file].imports[site.index]
            let isIgnored =
                ignoredImports.contains(site)
                || ignores[site.file]?.contains(where: { $0.covers(imported.range.lowerBound) }) == true
            let subject = "import of '\(imported.path[0])'"
            let need: Need
            switch verdict {
            case .notJudged(.notCompiled):
                continue
            case .used:
                need = .needed
            case .unused where isIgnored, .undecided where isIgnored:
                need = .needed
            case .unused:
                need = .unneeded(subject)
            case .undecided(let clauses):
                need = .undecided(subject: subject, by: Set(clauses.map(codebase.place(of:))))
            case .reexport, .notJudged:
                need = .notJudged
            }
            needs[pathPosition(FilePosition(file: site.file, position: imported.range.lowerBound))] = need
        }
        return needs
    }

    /// Each ignore directive on an import this store compiled: needed when the import is unused, superfluous
    /// otherwise.
    func importIgnoreVerdicts(_ verdicts: [ImportUse.Site: ImportUse.Verdict]) -> [IgnoreSite: IgnoreVerdict] {
        var ignoreVerdicts: [IgnoreSite: IgnoreVerdict] = [:]
        for (file, facts) in codebase.files.enumerated() {
            for directive in facts.directives {
                guard case .import(let index) = directive.effect else {
                    continue
                }
                switch verdicts[ImportUse.Site(file: file, index: index)]! {
                case .notJudged(.notCompiled):
                    continue
                case .unused:
                    ignoreVerdicts[site(of: directive, in: file)] = .needed
                case .used, .reexport, .undecided, .notJudged:
                    ignoreVerdicts[site(of: directive, in: file)] = .superfluous
                }
            }
        }
        return ignoreVerdicts
    }

    /// Whether `ignore` covers an unused import, which a scan would report without it.
    func coversUnusedImport(_ ignore: Ignore, _ verdicts: [ImportUse.Site: ImportUse.Verdict]) -> Bool {
        codebase.files[ignore.file].imports.indices.contains { index in
            verdicts[ImportUse.Site(file: ignore.file, index: index)] == .unused
                && ignore.covers(codebase.files[ignore.file].imports[index].range.lowerBound)
        }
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

/// Rules over places as a scan gathers them: once each place of a set is alive, a place is.
private struct PlaceRules {
    private var rules: [(keepers: Set<FilePosition>, kept: FilePosition)?] = []
    /// For each place, the rules in `rules` that keep it, and those whose keepers it is among, by index.
    private var keeping: [FilePosition: [Int]] = [:]
    private var waiting: [FilePosition: [Int]] = [:]

    /// Every place a rule names.
    var places: Set<FilePosition> {
        Set(keeping.keys).union(waiting.keys)
    }

    mutating func add(_ keepers: Set<FilePosition>, keeping kept: FilePosition) {
        keeping[kept, default: []].append(rules.count)
        for keeper in keepers {
            waiting[keeper, default: []].append(rules.count)
        }
        rules.append((keepers, kept))
    }

    /// The same rules but those that name `place`, each that keeps it joined with each that waits on it instead: what
    /// they keep once `place` is raised only by them.
    mutating func composeAway(_ place: FilePosition) {
        let indices = (keeping.removeValue(forKey: place) ?? [], waiting.removeValue(forKey: place) ?? [])
        let keepingIt = indices.0.compactMap { rules[$0] }
        let waitingOnIt = indices.1.compactMap { rules[$0] }
        for index in indices.0 + indices.1 {
            rules[index] = nil
        }
        for keeper in keepingIt {
            for waiter in waitingOnIt {
                let keepers = keeper.keepers.union(waiter.keepers).subtracting([place])
                if !keepers.contains(waiter.kept) {
                    add(keepers, keeping: waiter.kept)
                }
            }
        }
    }

    /// The rules through which a place of `read` can be raised, grouped by their keepers.
    func reading(_ read: Set<FilePosition>) -> [Set<FilePosition>: Set<FilePosition>] {
        var reached = read
        var pending = Array(read)
        while let place = pending.popLast() {
            for case let rule? in keeping[place, default: []].map({ rules[$0] }) {
                for keeper in rule.keepers where reached.insert(keeper).inserted {
                    pending.append(keeper)
                }
            }
        }
        var grouped: [Set<FilePosition>: Set<FilePosition>] = [:]
        for case let rule? in rules where reached.contains(rule.kept) {
            grouped[rule.keepers, default: []].insert(rule.kept)
        }
        return grouped
    }
}
