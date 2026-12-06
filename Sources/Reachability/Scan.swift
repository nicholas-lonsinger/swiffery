import IndexStoreReader

/// Which first-party declarations of one index store nothing uses, and which only tests reach.
public struct Scan: Sendable {
    /// Declarations no root reaches, sorted by path, line and column; an unused type stands for its members.
    public let unused: [Finding]
    /// Declarations outside test modules that only test roots reach, sorted like `unused`.
    public let reachedOnlyByTests: [Finding]

    /// Scans the first-party code `tree` holds, as `contents` records it.
    ///
    /// - Parameter testModules: Modules to treat as tests besides those the store shows to be.
    /// - Throws: `ScanError` when no file the store compiles is under the root, or a name in `testModules` is no module
    ///   of the store.
    public init(store contents: IndexStoreContents, tree: SourceTree, testModules: Set<String> = []) throws {
        let model = try StoreModel(store: contents, tree: tree)
        let unknown = testModules.subtracting(model.modules)
        guard unknown.isEmpty else {
            throw ScanError(
                "the index store has no module named \(unknown.sorted().joined(separator: ", "))")
        }

        var graph = RetentionGraph(symbolCount: model.symbols.count)
        Rules.references(model, into: &graph)
        Rules.membership(model, into: &graph)
        Rules.overridesAndWitnesses(model, into: &graph)
        Rules.superclassInitializers(model, into: &graph)
        Rules.deinitializersAndAccessors(model, into: &graph)
        Rules.objcMembers(model, into: &graph)
        Rules.caseIterableCases(model, into: &graph)
        Rules.rawValueCases(model, into: &graph)
        Rules.synthesizedCoding(model, into: &graph)

        // What runs when a program starts; the modules these roots are in run as programs.
        let entryPoints = Rules.topLevelCode(model)
        let tests = Rules.testDeclarations(model)
        let testModules = model.testModules(
            definingTests: Set(tests.flatMap { model.records[$0.record].modules }),
            named: Set(model.modules.indices.filter { testModules.contains(model.modules[$0]) }),
            programs: Set(entryPoints.flatMap { model.records[$0.record].modules }))
        let roots = entryPoints + Rules.unattributedReferences(model) + tests
        let isTestRoot = { (root: Rules.Root) in model.records[root.record].modules.allSatisfy(testModules.contains) }

        var traversal = Traversal(graph: graph)
        // Declarations outside the analyzed code are alive, whatever uses them.
        traversal.reach(from: model.symbols.indices.filter { !model.symbols[$0].isDefined })
        traversal.reach(from: roots.filter { !isTestRoot($0) }.map(\.symbol))
        let used = traversal.isAlive
        traversal.reach(from: roots.filter(isTestRoot).map(\.symbol))

        let findings = Findings(model: model, used: used, reached: traversal.isAlive, testModules: testModules)
        unused = findings.unused
        reachedOnlyByTests = findings.reachedOnlyByTests
    }

    /// What `swiffery scan` prints: each section's findings, less those in files `excluded` matches.
    public func report(excluding excluded: [Glob] = []) -> String {
        func lines(_ findings: [Finding]) -> String {
            findings.filter { finding in !excluded.contains { $0.matches(finding.path) } }.map { "\($0)\n" }.joined()
        }
        return "Unused:\n\(lines(unused))\nReached only by tests:\n\(lines(reachedOnlyByTests))"
    }
}

/// A declaration a scan reports, at the source position where it is written.
public struct Finding: Hashable, Sendable, CustomStringConvertible {
    /// The file's path relative to the root, its components joined by `/`.
    public let path: String
    public let line: Int
    public let column: Int
    public let kind: String
    public let name: String

    public var description: String {
        "\(path):\(line):\(column): \(kind) '\(name)'"
    }
}

/// The positions a traversal leaves unused or reaches only from test roots.
///
/// A file compiled into two modules defines a declaration twice at one position, so a finding is a position: it is
/// unused only when every declaration there is.
private struct Findings {
    private struct Position: Hashable {
        let path: String
        let line: Int
        let column: Int
    }

    private(set) var unused: [Finding] = []
    private(set) var reachedOnlyByTests: [Finding] = []

    init(model: StoreModel, used: [Bool], reached: [Bool], testModules: Set<ModuleID>) {
        func position(_ location: StoreModel.Location) -> Position {
            Position(path: model.records[location.record].path, line: location.line, column: location.column)
        }
        var declared: [Position: [SymbolID]] = [:]
        var listed: [Position: [SymbolID]] = [:]
        for (id, symbol) in model.symbols.enumerated() {
            let isListed = symbol.info.reportedKind != nil && !symbol.isAccessor
            for definition in symbol.definitions {
                declared[position(definition.location), default: []].append(id)
                if isListed, !definition.isImplicit {
                    listed[position(definition.location), default: []].append(id)
                }
            }
        }

        var unusedPositions: Set<Position> = []
        var testOnlyPositions: Set<Position> = []
        for (position, symbols) in listed {
            let declarations = declared[position]!
            if declarations.contains(where: { used[$0] }) {
                continue
            } else if !declarations.contains(where: { reached[$0] }) {
                unusedPositions.insert(position)
            } else if !symbols.allSatisfy({ symbol in
                model.symbols[symbol].definitions.allSatisfy {
                    model.records[$0.location.record].modules.allSatisfy(testModules.contains)
                }
            }) {
                testOnlyPositions.insert(position)
            }
        }

        // A member of a type listed in the same section goes unlisted: the type stands for it.
        func isListedType(around symbol: SymbolID, in section: Set<Position>) -> Bool {
            var type = model.enclosingType(of: symbol)
            while let enclosing = type {
                if model.symbols[enclosing].definitions.contains(where: {
                    !$0.isImplicit && section.contains(position($0.location))
                }) {
                    return true
                }
                type = model.enclosingType(of: enclosing)
            }
            return false
        }
        func findings(in section: Set<Position>) -> [Finding] {
            section.filter { position in !listed[position]!.contains { isListedType(around: $0, in: section) } }
                .map { position in
                    listed[position]!.map { symbol in
                        let info = model.symbols[symbol].info
                        return Finding(
                            path: position.path, line: position.line, column: position.column,
                            kind: info.reportedKind!, name: info.name)
                    }.min { ($0.kind, $0.name) < ($1.kind, $1.name) }!
                }
                .sorted { ($0.path, $0.line, $0.column) < ($1.path, $1.line, $1.column) }
        }
        unused = findings(in: unusedPositions)
        reachedOnlyByTests = findings(in: testOnlyPositions)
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
