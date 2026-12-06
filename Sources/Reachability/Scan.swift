import IndexStoreReader
import SourceFacts

/// What one index store and the first-party files it compiled show to be unused, or reached only by tests or by code
/// a release build leaves out, and the `// swiffery:` directives that are wrong or change nothing.
public struct Scan: Sendable {
    /// Sorted by kind, path, line, column and subject.
    public let findings: [Finding]

    /// Scans the first-party code `tree` holds, as `contents` records it and its files write it.
    ///
    /// - Parameter testModules: Modules to treat as tests besides those the store shows to be.
    /// - Throws: `ScanError` when no file the store compiles is under the root, a name in `testModules` is no module
    ///   of the store, a first-party file cannot be read, or a file does not declare what the store defines in it.
    public init(store contents: IndexStoreContents, tree: SourceTree, testModules: Set<String> = []) async throws {
        let model = try StoreModel(store: contents, tree: tree)
        let unknown = testModules.subtracting(model.modules)
        guard unknown.isEmpty else {
            throw ScanError(
                "the index store has no module named \(unknown.sorted().joined(separator: ", "))")
        }
        let codebase = try Codebase(model: model, files: await SourceParsing.facts(of: model.files))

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

        let entryPoints = Rules.entryPointTypes(codebase)
        let tests = Rules.testDeclarations(model)
        let testModules = model.testModules(
            definingTests: Set(tests.flatMap { model.records[$0.location.record].modules }),
            named: Set(model.modules.indices.filter { testModules.contains(model.modules[$0]) }),
            programs: Rules.programs(codebase, entryPoints: entryPoints))
        let roots = Rules.topLevelCode(codebase) + entryPoints + Rules.discoveredTypes(codebase) + tests
        let ignores = codebase.ignores

        // Declarations outside the analyzed code are alive, whatever uses them.
        let outside = model.symbols.indices.filter { !model.symbols[$0].isDefined }
        func liveness(from roots: [Rules.Root]) -> Liveness {
            let production = roots.filter { root in
                !model.records[root.location.record].modules.allSatisfy(testModules.contains)
                    && codebase.ships(at: root.location)
            }
            return Liveness(
                used: graph.alive(from: outside + production.map(\.symbol), onlyWhatShips: true),
                reached: graph.alive(from: outside + roots.map(\.symbol), onlyWhatShips: false))
        }
        let listing = Listing(codebase: codebase, testModules: testModules)
        let ignored = Rules.ignoredDeclarations(codebase, ignores)
        let declarations = listing.findings(in: listing.sections(liveness(from: roots + ignored)))
        let withoutIgnores = listing.sections(liveness(from: roots))
        let directives = listing.directiveFindings(ignores: ignores, sectionsWithoutThem: withoutIgnores)
        findings = (declarations + directives).sorted()
    }

    /// What `swiffery scan` prints: a section for each kind of finding, less the findings in files `excluded` matches.
    public func report(excluding excluded: [Glob] = []) -> String {
        let reported = findings.filter { finding in !excluded.contains { $0.matches(finding.path) } }
        return Finding.Kind.allCases.map { kind in
            "\(kind.title):\n" + reported.filter { $0.kind == kind }.map { "\($0)\n" }.joined()
        }.joined(separator: "\n")
    }
}

/// Something a scan reports, at the source position where it is written.
public struct Finding: Hashable, Sendable, Comparable, CustomStringConvertible {
    public enum Kind: Sendable, Hashable, Comparable, CaseIterable {
        /// A declaration nothing uses.
        case unused
        /// A declaration a release build compiles that only tests, or code only a debug build compiles, reach.
        case reachedOnlyByTests
        /// An ignore directive on code that is used without it.
        case superfluousIgnore
        /// A directive written where nothing takes it.
        case unattachedDirective
        /// A comment beginning `// swiffery:` that spells no directive.
        case malformedDirective

        /// The title of the report's section.
        var title: String {
            switch self {
            case .unused: "Unused"
            case .reachedOnlyByTests: "Reached only by tests"
            case .superfluousIgnore: "Superfluous ignores"
            case .unattachedDirective: "Unattached directives"
            case .malformedDirective: "Malformed directives"
            }
        }
    }

    public let kind: Kind
    /// The file's path relative to the root, its components joined by `/`.
    public let path: String
    public let line: Int
    public let column: Int
    /// What is there: a declaration's kind and name, as `instance method 'reset()'`, or a directive as written.
    public let subject: String

    public var description: String {
        "\(path):\(line):\(column): \(subject)"
    }

    public static func < (lhs: Finding, rhs: Finding) -> Bool {
        (lhs.kind, lhs.path, lhs.line, lhs.column, lhs.subject) < (
            rhs.kind, rhs.path, rhs.line, rhs.column, rhs.subject
        )
    }
}

/// What a traversal from a set of roots keeps alive: in a release build, from the roots that are not tests, and in a
/// debug build, from all of them.
private struct Liveness {
    let used: [Bool]
    let reached: [Bool]
}

/// The declarations a report can list, by the place they are written; a file compiled into two modules defines a
/// declaration twice at one place.
private struct Listing {
    fileprivate struct Place: Hashable {
        let file: FileID
        let position: Position

        init(_ definition: StoreModel.Definition) {
            file = definition.file
            position = definition.location.position
        }
    }

    private let codebase: Codebase
    private let testModules: Set<ModuleID>
    /// Every declaration defined at each place, implicit ones included.
    private var declared: [Place: [SymbolID]] = [:]
    /// The declarations at each place a finding can name.
    private var listed: [Place: [SymbolID]] = [:]
    /// Whether a build without `DEBUG` compiles what is written at each listed place.
    private var ships: [Place: Bool] = [:]

    init(codebase: Codebase, testModules: Set<ModuleID>) {
        self.codebase = codebase
        self.testModules = testModules
        for (id, symbol) in codebase.model.symbols.enumerated() {
            let isListed = symbol.info.reportedKind != nil && !symbol.isAccessor
            for definition in symbol.definitions {
                let place = Place(definition)
                declared[place, default: []].append(id)
                if isListed, !definition.isImplicit {
                    listed[place, default: []].append(id)
                    ships[place] = codebase.ships(at: definition.location)
                }
            }
        }
    }

    /// The section each listed place belongs in, before a listed type stands for its members; a place that belongs in
    /// none is left out.
    ///
    /// A place is unused when nothing reaches a declaration there. It is reached only by tests when something does,
    /// nothing that ships does, a release build compiles it, and a declaration there is outside the test modules.
    func sections(_ liveness: Liveness) -> [Place: Finding.Kind] {
        var sections: [Place: Finding.Kind] = [:]
        for (place, symbols) in listed {
            let declarations = declared[place]!
            if declarations.contains(where: { liveness.used[$0] }) {
                continue
            } else if !declarations.contains(where: { liveness.reached[$0] }) {
                sections[place] = .unused
            } else if ships[place]!, !symbols.allSatisfy(isInTestModules) {
                sections[place] = .reachedOnlyByTests
            }
        }
        return sections
    }

    private func isInTestModules(_ symbol: SymbolID) -> Bool {
        codebase.model.symbols[symbol].definitions.allSatisfy {
            codebase.model.records[$0.location.record].modules.allSatisfy(testModules.contains)
        }
    }

    /// The findings of each section; a member of a type listed in the same section goes unlisted, the type standing
    /// for it.
    func findings(in sections: [Place: Finding.Kind]) -> [Finding] {
        let model = codebase.model
        func isListedType(around symbol: SymbolID, in kind: Finding.Kind) -> Bool {
            var type = model.enclosingType(of: symbol)
            while let enclosing = type {
                if model.symbols[enclosing].definitions.contains(where: {
                    !$0.isImplicit && sections[Place($0)] == kind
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
                    let info = model.symbols[symbol].info
                    return finding(
                        kind, at: place.file, place.position, subject: "\(info.reportedKind!) '\(info.name)'")
                }.min()!
            }
    }

    /// Each malformed and unattached directive, and each ignore directive that covers declarations a report could list
    /// but that, in `sectionsWithoutThem`, which no ignore directive kept alive, are in no section.
    func directiveFindings(ignores: [Ignore], sectionsWithoutThem sections: [Place: Finding.Kind]) -> [Finding] {
        var findings: [Finding] = []
        for (file, facts) in codebase.files.enumerated() {
            for directive in facts.directives {
                switch directive.effect {
                case .unattached:
                    findings.append(
                        finding(.unattachedDirective, at: file, directive.position, subject: directive.text))
                case .malformed:
                    findings.append(finding(.malformedDirective, at: file, directive.position, subject: directive.text))
                case .file, .declarations, .import, .parameters, .missingParameters:
                    break
                }
            }
        }
        let places = Dictionary(grouping: listed.keys, by: \.file)
        for ignore in ignores {
            let covered = places[ignore.file, default: []].filter { ignore.covers($0.position) }
            if !covered.isEmpty, covered.allSatisfy({ sections[$0] == nil }) {
                findings.append(
                    finding(
                        .superfluousIgnore, at: ignore.file, ignore.directive.position, subject: ignore.directive.text))
            }
        }
        return findings
    }

    private func finding(_ kind: Finding.Kind, at file: FileID, _ position: Position, subject: String) -> Finding {
        Finding(
            kind: kind, path: codebase.model.files[file].path, line: position.line, column: position.column,
            subject: subject)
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
