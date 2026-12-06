import IndexStoreReader
import SourceFacts

/// What one index store and the first-party files it compiled show to be unused, used only by tests or by debug-only
/// code, or left undecided by code the store's build did not compile, the parameters function bodies do not use, the
/// imports the files do not need, the `// swiffery:` directives that are wrong or change nothing, and the first-party
/// resource files, and class names in them, the scan cannot read.
public struct Scan: Sendable {
    /// Sorted by kind, path, line, column and subject.
    public let findings: [Finding]

    /// Scans the first-party code `tree` holds, as `contents` records it and its files write it.
    ///
    /// - Parameter testModules: Modules to treat as tests besides those the store shows to be.
    /// - Throws: `ScanError` when no file the store compiles is under the root, a name in `testModules` is no module
    ///   of the store, whether a compiled file is first-party cannot be read, a first-party file cannot be read, or a
    ///   file does not declare what the store defines in it.
    public init(store contents: IndexStoreContents, tree: SourceTree, testModules: Set<String> = []) async throws {
        let model = try StoreModel(store: contents, tree: tree)
        let unknown = testModules.subtracting(model.modules)
        guard unknown.isEmpty else {
            throw ScanError(
                "the index store has no module named \(unknown.sorted().joined(separator: ", "))")
        }
        let codebase = try Codebase(model: model, files: await SourceParsing.facts(of: model.files))
        let resources = ResourceFile.read(in: tree, compiled: model.files.map(\.path))
        let imports = try await ImportUse(codebase: codebase)

        var graph = RetentionGraph(ships: codebase.ships)
        Rules.references(codebase, into: &graph)
        Rules.membership(model, into: &graph)
        Rules.overridesAndWitnesses(model, into: &graph)
        Rules.superclassInitializers(codebase, into: &graph)
        Rules.deinitializersAndAccessors(model, into: &graph)
        Rules.objcMembers(codebase, into: &graph)
        Rules.attributeCalledMembers(codebase, into: &graph)
        Rules.caseIterableCases(model, into: &graph)
        Rules.rawValueCases(model, into: &graph)
        Rules.synthesizedCoding(codebase, into: &graph)
        Rules.discoveredProperties(codebase, into: &graph)

        let entryPoints = Rules.entryPointTypes(codebase) + Rules.classesNamed(by: resources, codebase)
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
        let liveness = traversals.liveness(from: roots + ignoredRoots.joined())
        let declarations = listing.findings(in: listing.sections(liveness))
        let reportedParameters = parameters.reported(reached: liveness.reached, ignores: ignores, honouringNames: true)
        var withoutIgnores = traversals.liveness(from: roots)
        let sectionsWithoutIgnores = listing.sections(withoutIgnores)
        let parametersWithoutDirectives = parameters.reported(
            reached: withoutIgnores.reached, ignores: [], honouringNames: false)
        var directives = listing.malformedAndUnattachedDirectives() + listing.superfluousImportIgnores(imports.verdicts)
        for (ignore, roots) in zip(ignores, ignoredRoots) where ignore.coversCompiledCode {
            let marks = traversals.keepAlive(from: roots, in: &withoutIgnores)
            let changesReport =
                listing.coversUnusedImport(ignore, imports.verdicts)
                || listing.changesSections(from: sectionsWithoutIgnores, marked: marks, in: withoutIgnores)
                || parameters.reported(reached: withoutIgnores.reached, ignores: [ignore], honouringNames: false)
                    != parametersWithoutDirectives
            withoutIgnores.unmark(marks)
            if !changesReport {
                directives.append(
                    listing.finding(
                        .superfluousIgnore, at: ignore.file, ignore.directive.position, subject: ignore.directive.text))
            }
        }
        directives += parameters.superfluousNames(reached: liveness.reached, ignores: ignores)
        findings = (
            declarations + parameters.findings(reportedParameters)
                + listing.importFindings(imports.verdicts, ignores: ignores) + directives
                + resources.flatMap(\.findings)
        ).sorted()
    }

    /// What `swiffery scan` prints: a section for each kind of finding, less the findings in files `excluded` matches.
    public func report(excluding excluded: [Glob] = []) -> String {
        let reported = findings.filter { finding in !excluded.contains { $0.matches(finding.path) } }
        return Finding.Kind.allCases.map { kind in
            "\(kind.title):\n" + reported.filter { $0.kind == kind }.map { "\($0)\n" }.joined()
        }.joined(separator: "\n")
    }
}

/// Something a scan reports, at the place in a file where it is written.
public struct Finding: Hashable, Sendable, Comparable, CustomStringConvertible {
    public enum Kind: Sendable, Hashable, Comparable, CaseIterable {
        /// A declaration nothing uses.
        case unused
        /// A declaration a release build may compile that, of the code the store's build compiled, only tests or code
        /// a release build leaves out use.
        case usedOnlyByTestsOrDebugCode
        /// A declaration this store gives no verdict on: no code it compiled uses it in the build the verdict is about,
        /// and code it did not compile may, as that code names it, or names a declaration that uses it.
        case undecided
        /// A parameter its function's body does not use.
        case unusedParameter
        /// An import of a first-party module the file does not need.
        case unusedImport
        /// An ignore directive on code this store compiled that changes no other finding when it is the only one, or
        /// an `ignore:parameters` name whose parameter its function's body uses or an exemption covers.
        case superfluousIgnore
        /// A directive written where nothing takes it.
        case unattachedDirective
        /// A comment beginning `// swiffery:` that spells no directive, or an `ignore:parameters` naming a parameter
        /// the declaration it is on lacks.
        case malformedDirective
        /// A first-party resource file that cannot be read or parsed, or a directory under the root that cannot be
        /// listed.
        case unreadableResource
        /// A class name in a resource file that no declaration is matched to: only a build can resolve it, the runtime
        /// finds no class by it, or it is a mangled name the scan does not decode.
        case unresolvedClassName

        /// The title of the report's section.
        var title: String {
            switch self {
            case .unused: "Unused"
            case .usedOnlyByTestsOrDebugCode: "Used only by tests or debug-only code"
            case .undecided: "Undecided, as code this build did not compile may use them"
            case .unusedParameter: "Unused parameters"
            case .unusedImport: "Unused imports"
            case .superfluousIgnore: "Superfluous ignores"
            case .unattachedDirective: "Unattached directives"
            case .malformedDirective: "Malformed directives"
            case .unreadableResource: "Unreadable resource files"
            case .unresolvedClassName: "Unresolved class names in resource files"
            }
        }
    }

    /// Where in its file a finding is, as precisely as what it reports is known; cases in the order they sort.
    public enum Place: Hashable, Sendable, Comparable {
        /// The whole file: one that cannot be read, or a value in a format without lines.
        case file
        /// A line in a resource file, whose reader gives no column.
        case line(Int)
        /// A declaration's name, or a directive's comment.
        case position(line: Int, column: Int)
    }

    public let kind: Kind
    /// The file's path relative to the root, its components joined by `/`.
    public let path: String
    public let place: Place
    /// What is there: a declaration's kind and name, as `instance method 'reset()'`, an import's module, as
    /// `import of 'Foundation'`, a directive or a class name as written, or why a resource file cannot be read.
    public let subject: String

    public var description: String {
        switch place {
        case .file: "\(path): \(subject)"
        case .line(let line): "\(path):\(line): \(subject)"
        case .position(let line, let column): "\(path):\(line):\(column): \(subject)"
        }
    }

    public static func < (lhs: Finding, rhs: Finding) -> Bool {
        (lhs.kind, lhs.path, lhs.place, lhs.subject) < (rhs.kind, rhs.path, rhs.place, rhs.subject)
    }
}

/// What the scan's traversals keep alive, in each build a verdict is about.
private struct Liveness {
    /// In a build without `DEBUG`, from the roots that are not tests: what the compiled code that ships uses.
    var used: [Bool]
    /// As `used`, with each declaration named in code this store did not compile that such a build may compile, outside
    /// the test modules, as a root besides.
    var possiblyUsed: [Bool]
    /// In this store's build, from every root.
    var reached: [Bool]
    /// As `reached`, with each declaration named in code this store did not compile as a root besides.
    var possiblyReached: [Bool]
}

/// The retention graph, and the roots that every traversal of it starts from.
private struct Traversals {
    private let graph: RetentionGraph
    private let codebase: Codebase
    private let testModules: Set<ModuleID>
    /// The declarations outside the analyzed code, alive whatever uses them.
    private let outside: [SymbolID]
    /// What the names in the clauses this store did not compile may refer to: those a build without `DEBUG` may
    /// compile outside the test modules, and all of them.
    private let namedWhereShipping: [SymbolID]
    let namedAnywhere: [SymbolID]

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
        let used = graph.alive(from: outside + roots.filter(isProduction).map(\.symbol), onlyWhatShips: true)
        var possiblyUsed = used
        graph.keepAlive(from: namedWhereShipping, in: &possiblyUsed, onlyWhatShips: true)
        let reached = graph.alive(from: outside + roots.map(\.symbol), onlyWhatShips: false)
        var possiblyReached = reached
        graph.keepAlive(from: namedAnywhere, in: &possiblyReached, onlyWhatShips: false)
        return Liveness(used: used, possiblyUsed: possiblyUsed, reached: reached, possiblyReached: possiblyReached)
    }

    /// Marks in `liveness` what `roots` keep alive besides, and returns what it marked in each view.
    func keepAlive(from roots: [Rules.Root], in liveness: inout Liveness) -> Liveness.Marks {
        let production = roots.filter(isProduction).map(\.symbol)
        let all = roots.map(\.symbol)
        return Liveness.Marks(
            used: graph.keepAlive(from: production, in: &liveness.used, onlyWhatShips: true),
            possiblyUsed: graph.keepAlive(from: production, in: &liveness.possiblyUsed, onlyWhatShips: true),
            reached: graph.keepAlive(from: all, in: &liveness.reached, onlyWhatShips: false),
            possiblyReached: graph.keepAlive(from: all, in: &liveness.possiblyReached, onlyWhatShips: false))
    }

    /// Whether a root keeps what it roots alive in a build without `DEBUG`: it is outside the test modules, and such a
    /// build may compile the code that makes it a root.
    private func isProduction(_ root: Rules.Root) -> Bool {
        !codebase.model.records[root.location.record].modules.allSatisfy(testModules.contains)
            && codebase.ships(at: root.location)
    }
}

extension Liveness {
    /// What one traversal marked in each view.
    struct Marks {
        let used: [SymbolID]
        let possiblyUsed: [SymbolID]
        let reached: [SymbolID]
        let possiblyReached: [SymbolID]

        var all: some Sequence<SymbolID> {
            [used, possiblyUsed, reached, possiblyReached].joined()
        }
    }

    mutating func unmark(_ marks: Marks) {
        marks.used.forEach { used[$0] = false }
        marks.possiblyUsed.forEach { possiblyUsed[$0] = false }
        marks.reached.forEach { reached[$0] = false }
        marks.possiblyReached.forEach { possiblyReached[$0] = false }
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

    init(codebase: Codebase, testModules: Set<ModuleID>) {
        self.codebase = codebase
        self.testModules = testModules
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

    /// The section each listed place belongs in, before a listed type stands for its members; a place that belongs in
    /// none is left out.
    func sections(_ liveness: Liveness) -> [FilePosition: Finding.Kind] {
        var sections: [FilePosition: Finding.Kind] = [:]
        for place in listed.keys {
            sections[place] = section(of: place, liveness)
        }
        return sections
    }

    /// The section a listed place belongs in.
    ///
    /// Production code is used when what ships keeps a declaration there alive; else undecided when code this store did
    /// not compile that may ship may use it; else used only by tests or debug-only code when something compiled keeps
    /// it alive. Any other code, which no release build uses, is listed only when nothing compiled keeps it alive. Code
    /// nothing compiled keeps alive is undecided when code this store did not compile may use it, and unused otherwise.
    private func section(of place: FilePosition, _ liveness: Liveness) -> Finding.Kind? {
        let declarations = declared[place]!
        func isAlive(in view: [Bool]) -> Bool {
            declarations.contains { view[$0] }
        }
        if isAlive(in: liveness.used) {
            return nil
        }
        if isProduction[place]! {
            if isAlive(in: liveness.possiblyUsed) {
                return .undecided
            }
            if isAlive(in: liveness.reached) {
                return .usedOnlyByTestsOrDebugCode
            }
        } else if isAlive(in: liveness.reached) {
            return nil
        }
        return isAlive(in: liveness.possiblyReached) ? .undecided : .unused
    }

    /// Whether marking `marks`, which turned the liveness `sections` was taken from into `liveness`, moves a listed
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

    /// The findings of each section; a member of a type listed in the same section goes unlisted, the type standing
    /// for it.
    func findings(in sections: [FilePosition: Finding.Kind]) -> [Finding] {
        let model = codebase.model
        func isListedType(around symbol: SymbolID, in kind: Finding.Kind) -> Bool {
            var type = model.enclosingType(of: symbol)
            while let enclosing = type {
                if model.symbols[enclosing].definitions.contains(where: {
                    !$0.isImplicit && sections[FilePosition($0)] == kind
                }) {
                    return true
                }
                type = model.enclosingType(of: enclosing)
            }
            return false
        }
        return sections.filter { place, kind in !listed[place]!.contains { isListedType(around: $0, in: kind) } }
            .map { place, kind in
                listed[place]!.map { symbol in
                    finding(kind, at: place.file, place.position, subject: subject(of: symbol))
                }.min()!
            }
    }

    /// A declaration's kind, as the source writes it where the store's kind covers several, and its name.
    private func subject(of symbol: SymbolID) -> String {
        let info = codebase.model.symbols[symbol].info
        let kind = codebase.declarations[symbol].contains { $0.kind == .actor } ? "actor" : info.reportedKind!
        return "\(kind) '\(info.name)'"
    }

    /// Each malformed and unattached directive.
    func malformedAndUnattachedDirectives() -> [Finding] {
        var findings: [Finding] = []
        for (file, facts) in codebase.files.enumerated() {
            for directive in facts.directives {
                switch directive.effect {
                case .unattached:
                    findings.append(
                        finding(.unattachedDirective, at: file, directive.position, subject: directive.text))
                case .malformed, .missingParameters:
                    findings.append(finding(.malformedDirective, at: file, directive.position, subject: directive.text))
                case .file, .declarations, .import, .parameters:
                    break
                }
            }
        }
        return findings
    }

    /// Each unused import that no ignore directive covers.
    func importFindings(_ verdicts: [ImportUse.Site: ImportUse.Verdict], ignores: [Ignore]) -> [Finding] {
        var ignoredImports = Set<ImportUse.Site>()
        for (file, facts) in codebase.files.enumerated() {
            for directive in facts.directives {
                if case .import(let index) = directive.effect {
                    ignoredImports.insert(ImportUse.Site(file: file, index: index))
                }
            }
        }
        let ignores = Dictionary(grouping: ignores, by: \.file)
        return verdicts.compactMap { site, verdict in
            let imported = codebase.files[site.file].imports[site.index]
            guard verdict == .unused, !ignoredImports.contains(site),
                ignores[site.file]?.contains(where: { $0.covers(imported.range.lowerBound) }) != true
            else {
                return nil
            }
            return finding(
                .unusedImport, at: site.file, imported.range.lowerBound, subject: "import of '\(imported.path[0])'")
        }
    }

    /// Each ignore directive on an import this store compiled that is not unused.
    func superfluousImportIgnores(_ verdicts: [ImportUse.Site: ImportUse.Verdict]) -> [Finding] {
        codebase.files.enumerated().flatMap { file, facts in
            facts.directives.compactMap { directive -> Finding? in
                guard case .import(let index) = directive.effect,
                    ![.unused, .notJudged(.notCompiled)].contains(verdicts[ImportUse.Site(file: file, index: index)]!)
                else {
                    return nil
                }
                return finding(.superfluousIgnore, at: file, directive.position, subject: directive.text)
            }
        }
    }

    /// Whether `ignore` covers an unused import, which a scan would report without it.
    func coversUnusedImport(_ ignore: Ignore, _ verdicts: [ImportUse.Site: ImportUse.Verdict]) -> Bool {
        codebase.files[ignore.file].imports.indices.contains { index in
            verdicts[ImportUse.Site(file: ignore.file, index: index)] == .unused
                && ignore.covers(codebase.files[ignore.file].imports[index].range.lowerBound)
        }
    }

    func finding(_ kind: Finding.Kind, at file: FileID, _ position: Position, subject: String) -> Finding {
        Finding(
            kind: kind, path: codebase.model.files[file].path,
            place: .position(line: position.line, column: position.column), subject: subject)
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
