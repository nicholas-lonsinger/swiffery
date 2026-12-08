import IndexStoreReader
import SourceFacts

/// The `public` and `open` keywords on the first-party declarations this store compiled, and the rules that keep them:
/// those no rule keeps, written `internal` in their place, every one at once, and deleted where written on an
/// extension, leave every module compiling.
///
/// A keyword is kept when lowering it could fail a compilation: when what it makes public, or `package`, a module that
/// is not the declaration's own refers to, the interface of a declaration that stays exported names, or the compiler
/// requires public; and when what it is on is beyond what the store and the source show. What is kept drags its
/// interface along: a rule keeps keywords once others are kept, and what is kept is the least set of keywords that
/// holds every rule, of this build and of each build combined with it.
///
/// A declaration is exported when every access level it takes, its own and that of each declaration around it, is
/// `package` or above with each `public` or `open` among them kept. An extension's members take its level when they
/// write none; an enumeration's cases, a protocol's requirements, an accessor and a member the compiler wrote take
/// that of the declaration they belong to.
struct PublicAccess {
    /// A `public` or `open` written on declarations this store compiled.
    private struct Keyword {
        let file: FileID
        let position: Position
        /// `public` or `open`.
        let name: String
        /// The declaration that names it in a finding: the first it is written on.
        let symbol: SymbolID
    }

    private let codebase: Codebase
    private let keywords: [Keyword]
    /// The keywords written on the declarations at each place a declaration is defined.
    private let keywordsAt: [FilePosition: [Int]]
    /// What keeps the keywords, by their places, besides an ignore directive that covers one and the declaration it
    /// is on being unused.
    private let rules: KeepRules

    /// - Parameter namedInUncompiledCode: The declarations that code this store did not compile may name, each with
    ///   the clauses that name it.
    /// - Parameter entryPoints: What runs when a program starts: an entry point type, and the `main()` the compiler
    ///   calls on it, which the store records no call of.
    /// - Parameter imports: What the store records each import to load.
    init(
        _ codebase: Codebase, namedInUncompiledCode: [SymbolID: Set<ClauseID>], entryPoints: [Rules.Root],
        imports: ImportUse
    ) {
        self.codebase = codebase
        let model = codebase.model

        var keywords: [Keyword] = []
        var keywordIDs: [FilePosition: Int] = [:]
        var keywordsAt: [FilePosition: [Int]] = [:]
        var written = [Int?](repeating: nil, count: model.symbols.count)
        for (id, symbol) in model.symbols.enumerated() {
            guard let definition = symbol.definitions.first(where: { !$0.isImplicit }),
                let modifier = codebase.declarations[id].first?.modifiers.first(where: \.isPublic)
            else {
                continue
            }
            let place = FilePosition(file: definition.file, position: modifier.position)
            let found = Keyword(file: definition.file, position: modifier.position, name: modifier.name, symbol: id)
            let keyword: Int
            if let known = keywordIDs[place] {
                keyword = known
                func order(_ symbol: SymbolID) -> (Position, String) {
                    (model.symbols[symbol].definitions[0].location.position, codebase.subject(of: symbol))
                }
                if order(id) < order(keywords[known].symbol) {
                    keywords[known] = found
                }
            } else {
                keyword = keywords.count
                keywordIDs[place] = keyword
                keywords.append(found)
            }
            written[id] = keyword
            for definition in symbol.definitions where !definition.isImplicit {
                keywordsAt[FilePosition(definition), default: []].append(keyword)
            }
        }
        self.keywords = keywords
        self.keywordsAt = keywordsAt

        var computed = [Chain?](repeating: nil, count: model.symbols.count)
        for id in model.symbols.indices {
            _ = Self.chain(of: id, &computed, written, codebase)
        }
        let chains = computed.map { $0! }
        func isExportable(_ symbol: SymbolID) -> Bool {
            chains[symbol].floor >= .package
        }

        // Each rule over keywords by index: once those of the key are kept, those of the value are.
        var rules: [Set<Int>: Set<Int>] = [:]
        func add(_ kept: some Sequence<Int>, onceKept keywords: Set<Int>) {
            let added = Set(kept).subtracting(keywords)
            if !added.isEmpty {
                rules[keywords, default: []].formUnion(added)
            }
        }
        func demanding(_ symbols: some Sequence<SymbolID>) -> [Int] {
            symbols.flatMap { chains[$0].keywords }
        }

        let requiredMembers = Self.requiredMembers(codebase)
        let references = References(codebase, imports, requiredMembers: requiredMembers)
        let calledFromOtherModules = entryPoints.filter { root in
            !Set(model.symbols[root.symbol].definingModules).isSuperset(of: model.records[root.location.record].modules)
        }
        add(
            demanding(
                references.inInlinableCode + references.fromOtherModules + references.inABIInterfaces
                    + calledFromOtherModules.map(\.symbol)),
            onceKept: [])
        // Lowering the declarations whose interfaces name a `public` or `package` import's module leaves the import
        // unused at its level, which `swiftc` warns about.
        let withAccessImports = Set(
            codebase.files.indices.filter { file in
                codebase.files[file].imports.flatMap(\.modifiers).contains { ["public", "package"].contains($0.name) }
            })
        add(keywords.indices.filter { withAccessImports.contains(keywords[$0].file) }, onceKept: [])

        func interface(of symbol: SymbolID) -> [Int] {
            var demanded = demanding(references.interface[symbol, default: []])
            if let parent = model.symbols[symbol].parent, model.symbols[parent].info.kind == .extension {
                demanded += demanding(references.interface[parent, default: []])
            }
            return demanded
        }
        let demandingChain = Self.exportedByName.union(Self.publicThroughout)
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined {
            let declarations = codebase.declarations[id]
            let attributes = declarations.flatMap(\.attributes).map(\.name)
            if attributes.contains(where: demandingChain.contains) {
                add(chains[id].keywords, onceKept: [])
            }
            if isExportable(id) {
                // While it is exported: its interface, through the interfaces of the declarations an untyped initial
                // value refers to, and the members its attributes require.
                var demanded = demanding(requiredMembers[id, default: []]) + interface(of: id)
                if var pending = references.initialValue[id] {
                    var visited: Set<SymbolID> = [id]
                    while let value = pending.popLast() {
                        if visited.insert(value).inserted {
                            demanded += interface(of: value)
                            pending += references.initialValue[value, default: []]
                        }
                    }
                }
                if !demanded.isEmpty {
                    add(demanded, onceKept: Set(chains[id].keywords))
                }
            }
            guard let keyword = chains[id].own else {
                continue
            }
            let inMixedModule = symbol.definitions.contains { definition in
                !model.withClangModule.isDisjoint(with: model.records[definition.location.record].modules)
            }
            if inMixedModule || attributes.contains(where: Self.publicOwnLevel.contains)
                || declarations.contains(where: { $0.modifiers.contains(where: \.setsSetterAtInternalOrAbove) })
            {
                add([keyword], onceKept: [])
            }
            // What the compiler requires to stay while the keyword does.
            switch symbol.info.kind {
            case .extension:
                add(symbol.extendedType.flatMap { chains[$0].own }.map { [$0] } ?? [], onceKept: [keyword])
            case .class where keywords[keyword].name == "open":
                for base in symbol.supertypes where model.symbols[base].info.kind == .class {
                    add(chains[base].own.map { [$0] } ?? [], onceKept: [keyword])
                }
            case .constructor where declarations.contains(where: { $0.modifiers.contains { $0.name == "required" } }):
                if let type = symbol.parent, let typeKeyword = chains[type].own,
                    keywords[typeKeyword].name == "open"
                {
                    add([keyword], onceKept: [typeKeyword])
                }
            default:
                break
            }
        }
        // A witness or an override while its conformer, or subclass, and its base are exported.
        for obligation in Self.obligations(model)
        where isExportable(obligation.conformer) && isExportable(obligation.base) {
            add(
                chains[obligation.witness].keywords,
                onceKept: Set(chains[obligation.conformer].keywords + chains[obligation.base].keywords))
        }

        var untilCompiled: [Set<ClauseID>: Set<Int>] = [:]
        for (symbol, clauses) in namedInUncompiledCode {
            untilCompiled[clauses, default: []].formUnion(chains[symbol].keywords)
        }
        func places(_ indices: Set<Int>) -> Set<PathPosition> {
            Set(indices.map { PathPosition(path: model.files[keywords[$0].file].path, keywords[$0].position) })
        }
        self.rules = KeepRules(
            rules: Dictionary(uniqueKeysWithValues: rules.map { (places($0), places($1)) }),
            untilCompiled: Dictionary(
                untilCompiled.filter { !$0.value.isEmpty }.map { (Set($0.map(codebase.place(of:))), places($1)) },
                uniquingKeysWith: { $0.union($1) }))
    }

    /// The attributes that name a declaration to code in another language or to the linker, which the store does not
    /// connect to it.
    private static let exportedByName: Set<String> = ["_cdecl", "cdecl", "_silgen_name", "_expose"]

    /// The attributes `swiftc` 6.4.2 rejects on a declaration whose own level, written or taken from its extension, is
    /// `internal`.
    private static let publicOwnLevel: Set<String> = ["frozen", "_fixed_layout", "_spi", "nonexhaustive"]

    /// The attributes `swiftc` 6.4.2 rejects, or warns about, on a declaration that is not `public` with every
    /// declaration around it.
    private static let publicThroughout: Set<String> = ["backDeployed", "_backDeploy", "_originallyDefinedIn"]

    /// Each keyword, with the declarations it is written on at `listed`, the places the report can list a declaration
    /// at, the rules, and the keywords each of `ignores` covers, by its site.
    func verdicts(listed: Set<PathPosition>, ignores: [IgnoreSite: Ignore]) -> PublicKeywords {
        var declarations = [Set<PathPosition>](repeating: [], count: keywords.count)
        for (place, written) in keywordsAt {
            let declaration = pathPosition(place.file, place.position)
            if listed.contains(declaration) {
                written.forEach { declarations[$0].insert(declaration) }
            }
        }
        let judged = keywords.enumerated().map { index, keyword in
            (
                pathPosition(keyword.file, keyword.position),
                PublicKeyword(
                    subject: "\(keyword.name) \(codebase.subject(of: keyword.symbol))",
                    declarations: declarations[index])
            )
        }
        return PublicKeywords(
            judged: Dictionary(uniqueKeysWithValues: judged), rules: rules,
            ignored: ignores.mapValues(keywords(coveredBy:)).filter { !$0.value.isEmpty })
    }

    /// The places of the keywords `ignore` covers.
    private func keywords(coveredBy ignore: Ignore) -> Set<PathPosition> {
        Set(
            keywords.lazy.filter { $0.file == ignore.file && ignore.covers($0.position) }.map {
                pathPosition($0.file, $0.position)
            })
    }

    private func pathPosition(_ file: FileID, _ position: Position) -> PathPosition {
        PathPosition(path: codebase.model.files[file].path, position)
    }
}

extension PublicAccess {
    /// An access level, in increasing order; `open` is `public`'s.
    fileprivate enum Level: Int, Comparable {
        case `private`, `fileprivate`, `internal`, `package`, `public`

        init?(_ modifier: Modifier) {
            guard modifier.detail == nil else {
                return nil
            }
            switch modifier.name {
            case "private": self = .private
            case "fileprivate": self = .fileprivate
            case "internal": self = .internal
            case "package": self = .package
            case "public", "open": self = .public
            default: return nil
            }
        }

        static func < (lhs: Level, rhs: Level) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    /// The access levels a declaration takes: the least of those no keyword gives, and the keywords that give the
    /// others.
    fileprivate struct Chain {
        var floor: Level
        var keywords: [Int]
        /// The keyword that gives the declaration its own level: written on it, or on the extension it takes its level
        /// from.
        var own: Int?
    }

    /// The chain of `symbol`, and of each declaration it takes a level from.
    ///
    /// - Parameter written: The keyword written on each declaration.
    private static func chain(
        of symbol: SymbolID, _ chains: inout [Chain?], _ written: [Int?], _ codebase: Codebase
    ) -> Chain {
        if let chain = chains[symbol] {
            return chain
        }
        let model = codebase.model
        let info = model.symbols[symbol]
        var chain: Chain
        if !info.isDefined {
            // Outside the analyzed code, which this scan lowers nothing of.
            chain = Chain(floor: .public, keywords: [])
        } else if info.info.kind == .parameter || info.info.kind == .extension
            || info.info.subkind == .swiftGenericTypeParam
        {
            chain = Chain(floor: .private, keywords: [], own: written[symbol])
        } else {
            let parent = info.parent.map { model.symbols[$0] }
            var level: Level?
            var keyword: Int?
            let declarations = codebase.declarations[symbol]
            if let modifier = declarations.first?.modifiers.lazy.compactMap(Level.init).first {
                level = modifier
                keyword = written[symbol]
            } else if declarations.isEmpty || info.isAccessor || info.info.kind == .enumConstant
                || info.info.subkind == .swiftAssociatedType || parent?.info.kind == .protocol
            {
                level = nil
            } else if let extensionID = info.parent, parent?.info.kind == .extension {
                // A member of a `private` extension is `fileprivate`.
                level = codebase.declarations[extensionID].first?.modifiers.lazy.compactMap(Level.init).first
                    .map { max($0, .fileprivate) } ?? .internal
                keyword = level == .public ? written[extensionID] : nil
            } else {
                level = .internal
            }
            chain = Chain(
                floor: keyword == nil ? level ?? .public : .public, keywords: keyword.map { [$0] } ?? [], own: keyword)
            if declarations.isEmpty {
                // An initializer the compiler writes for a subclass to inherit one is as accessible as the one it
                // inherits; a declaration a macro attached to another writes beside it, as `@TaskLocal` writes
                // `$name`, is given that one's level.
                for base in info.bases + Self.attachedDeclarations(of: symbol, codebase) {
                    let inherited = Self.chain(of: base, &chains, written, codebase)
                    chain.floor = min(chain.floor, inherited.floor)
                    chain.keywords += inherited.keywords
                }
            }
            let context: SymbolID?? =
                switch parent?.info.kind {
                case nil: .some(nil)
                case .extension?: .some(parent!.extendedType)
                case .class?, .struct?, .enum?, .protocol?: .some(info.parent)
                default: info.isAccessor ? .some(info.parent) : nil
                }
            switch context {
            case .some(let around?):
                let outer = Self.chain(of: around, &chains, written, codebase)
                chain.floor = min(chain.floor, outer.floor)
                chain.keywords += outer.keywords
            case .some(nil):
                break
            case nil:
                // Inside a function: a local declaration's parameter, which nothing outside the function names.
                chain.floor = .private
            }
        }
        chains[symbol] = chain
        return chain
    }

    /// The declarations whose attributes the definitions of `symbol`, which no declaration writes, are in: those of
    /// the macros that wrote it.
    private static func attachedDeclarations(of symbol: SymbolID, _ codebase: Codebase) -> [SymbolID] {
        codebase.model.symbols[symbol].definitions.compactMap { definition in
            let position = definition.location.position
            let facts = codebase.files[definition.file]
            guard let index = facts.innermostDeclaration(containing: position),
                facts.declarations[index].attributes.contains(where: { $0.range.contains(position) })
            else {
                return nil
            }
            return codebase.definedAt[definition.location.record][index]
        }
    }

    /// A witness or an override, which the compiler requires to be as accessible as the least of its conformer and
    /// its base.
    fileprivate struct Obligation {
        let witness: SymbolID
        /// The conforming type, or the subclass.
        let conformer: SymbolID
        let base: SymbolID
    }

    private static func obligations(_ model: StoreModel) -> [Obligation] {
        model.witnesses.compactMap { witness in
            guard model.symbols[witness.witness].isDefined, let conformer = model.conformingType(of: witness) else {
                return nil
            }
            return Obligation(witness: witness.witness, conformer: conformer, base: witness.base)
        }
    }

    /// For each type, the members the compiler requires it to have, or to be as accessible as it is, for an attribute
    /// it carries, and those it calls for an attribute where the store records no call, which code in another module
    /// may make: those `Rules.attributeTypes` gives, and a wrapper's own `init(wrappedValue:)` and initializer that
    /// takes no argument (`swiftc` 6.4.2).
    private static func requiredMembers(_ codebase: Codebase) -> [SymbolID: [SymbolID]] {
        let model = codebase.model
        let attributeTypes = Rules.attributeTypes(codebase)
        var members: [SymbolID: [SymbolID]] = [:]
        for (id, symbol) in model.symbols.enumerated() where symbol.isDefined && !symbol.isImplicit {
            for type in attributeTypes[id] {
                members[type, default: []].append(id)
            }
            if symbol.info.kind == .constructor, let type = symbol.parent,
                codebase.declarations[type].contains(where: { declaration in
                    declaration.attributes.contains { $0.name == "propertyWrapper" }
                }),
                symbol.info.name.hasPrefix("init(wrappedValue:") || Rules.takesNoArgument(id, codebase)
            {
                members[type, default: []].append(id)
            }
        }
        return members
    }
}

/// What the references the store records in first-party files refer to, by where they are written.
private struct References {
    /// For each declaration, the targets of the references in its interface.
    private(set) var interface: [SymbolID: [SymbolID]] = [:]
    /// For each variable whose type is not written, the targets of the references in its initial value.
    private(set) var initialValue: [SymbolID: [SymbolID]] = [:]
    /// The targets of the references in a declaration the compiler can inline into another module: one carrying
    /// `@inlinable`, `@_alwaysEmitIntoClient` or `@_transparent`, or a `@frozen` type, whose stored properties' types
    /// and initial values are its layout.
    private(set) var inInlinableCode: [SymbolID] = []
    /// The targets of the references in the interface of a `@usableFromInline` declaration, which code the compiler
    /// inlines into another module can call.
    private(set) var inABIInterfaces: [SymbolID] = []
    /// The declarations a record names, or code in it refers to, or the compiler requires of a type it defines for an
    /// attribute, that a module other than theirs compiles, where the record compiled no `@testable` import of their
    /// module, or that a file in another language or outside the first-party ones names.
    private(set) var fromOtherModules: [SymbolID] = []

    private static let inlinable: Set<String> = ["inlinable", "_alwaysEmitIntoClient", "_transparent", "frozen"]

    /// The kinds of declaration whose global actor is part of their interface; `swiftc` 6.4.2 accepts a less accessible
    /// one on any other.
    private static let isolatedInInterface: Set<Declaration.Kind> = [
        .class, .struct, .enum, .protocol, .initializer, .subscript,
    ]

    /// - Parameter requiredMembers: For each type, the members the compiler requires of it for an attribute it carries.
    init(_ codebase: Codebase, _ imports: ImportUse, requiredMembers: [SymbolID: [SymbolID]]) {
        let model = codebase.model
        var inlinable: [FileID: [Bool]] = [:]
        // The references in inheritance entries, until what each entry names is known: a protocol a type conforms to
        // is not part of its interface; its superclass, an enumeration's raw type, or what an extension's or a
        // protocol's entries name is.
        var entries: [(user: SymbolID, target: SymbolID, record: RecordID, entry: Position)] = []
        var entryNames: [RecordID: [Position: SymbolID]] = [:]
        // The references in attributes, until which attributes name a macro is known: a macro's expansion, which the
        // store places at the attribute, can declare members whose interfaces name what it refers to. One whose module
        // this store compiled can expand to anything; one of the toolchain or an SDK is taken to expand to nothing
        // public that names a declaration the attached declaration's interface does not.
        var attributed: [(user: SymbolID, target: SymbolID, record: RecordID, attribute: Position)] = []
        var macroNames: Set<FilePosition> = []
        let compiled = Set(model.modules)
        for use in codebase.uses {
            let record = use.location.record
            guard let file = model.records[record].file else {
                continue
            }
            let facts = codebase.files[file]
            let position = use.location.position
            // A local declaration holds no symbol: the store attributes its references to the declaration around it.
            guard var index = facts.innermostDeclaration(containing: position) else {
                continue
            }
            while facts.declarations[index].isLocal, let parent = facts.declarations[index].parent {
                index = parent
            }
            if inlinable[file] == nil {
                var inside = [Bool](repeating: false, count: facts.declarations.count)
                for (index, declaration) in facts.declarations.enumerated() {
                    inside[index] =
                        declaration.attributes.contains { Self.inlinable.contains($0.name) }
                        || declaration.parent.map { inside[$0] } == true
                }
                inlinable[file] = inside
            }
            if inlinable[file]![index] {
                inInlinableCode.append(use.target)
            }
            let declaration = facts.declarations[index]
            guard !declaration.isLocal, let user = codebase.definedAt[record][index],
                !declaration.implementation.contains(where: { $0.contains(position) })
            else {
                continue
            }
            if let attribute = declaration.attributes.first(where: { $0.range.contains(position) }) {
                let target = model.symbols[use.target].info
                if attribute.position == position, target.kind == .macro,
                    target.swiftModule.map(compiled.contains) == true
                {
                    macroNames.insert(FilePosition(file: file, position: position))
                }
                // A property wrapper's type is part of the wrapped property's interface, and a global actor of the
                // interface of a kind `isolatedInInterface` holds; what any other attribute names is not.
                let named = Set(codebase.declarations[use.target].flatMap(\.attributes).map(\.name))
                guard attribute.position == position,
                    named.contains("propertyWrapper")
                        || named.contains("globalActor") && Self.isolatedInInterface.contains(declaration.kind)
                else {
                    attributed.append((user, use.target, record, attribute.position))
                    continue
                }
            } else if let entry = declaration.inheritance.first(where: { $0.range.contains(position) }) {
                switch declaration.kind {
                case .extension:
                    continue
                case .class, .struct, .enum, .actor:
                    if entry.position == position {
                        entryNames[record, default: [:]][position] = use.target
                    }
                    entries.append((user, use.target, record, entry.position))
                    continue
                default:
                    break
                }
            }
            interface[user, default: []].append(use.target)
            if declaration.untypedInitialValue?.contains(position) == true {
                initialValue[user, default: []].append(use.target)
            }
            if codebase.declarations[user].contains(where: { $0.attributes.contains { $0.name == "usableFromInline" } })
            {
                inABIInterfaces.append(use.target)
            }
        }
        for (user, target, record, entry) in entries
        where entryNames[record]?[entry].map({ model.symbols[$0].info.kind != .protocol }) ?? true {
            interface[user, default: []].append(target)
        }
        for (user, target, record, attribute) in attributed
        where macroNames.contains(FilePosition(file: model.records[record].file!, position: attribute)) {
            interface[user, default: []].append(target)
        }

        let moduleIDs = Dictionary(uniqueKeysWithValues: model.modules.enumerated().map { ($1, $0) })
        // Code in another language sees a Swift declaration through the generated header, which holds only the public
        // declarations of a framework; what a generated file names can be in its interface, which the scan does not
        // read.
        let seesInternal: [Set<ModuleID>?] = model.records.enumerated().map { recordID, record in
            record.file.flatMap { file in
                guard record.path.hasSuffix(".swift") else {
                    return nil
                }
                let testable = imports.compiledImports[recordID].compactMap { index, module in
                    codebase.files[file].imports[index].attributes.contains { $0.name == "testable" }
                        ? moduleIDs[module] : nil
                }
                return Set(record.modules).union(testable)
            }
        }
        func note(_ symbol: SymbolID, namedIn record: RecordID) {
            if model.symbols[symbol].isDefined,
                seesInternal[record].map({ !$0.isSuperset(of: model.symbols[symbol].definingModules) }) ?? true
            {
                fromOtherModules.append(symbol)
            }
        }
        for (recordID, record) in model.records.enumerated() {
            guard let names = record.names else {
                continue
            }
            for symbol in Set(names.related.keys).union(names.unrelated.map(\.symbol)) {
                note(symbol, namedIn: recordID)
            }
        }
        for use in codebase.uses {
            note(use.target, namedIn: use.location.record)
        }
        for reference in codebase.unattributedReferences {
            note(reference.target, namedIn: reference.location.record)
        }
        for (type, members) in requiredMembers {
            for definition in model.symbols[type].definitions {
                members.forEach { note($0, namedIn: definition.location.record) }
            }
        }
    }
}

extension Modifier {
    /// Whether it is `public` or `open`, for the declaration and not only its setter.
    fileprivate var isPublic: Bool {
        detail == nil && ["public", "open"].contains(name)
    }

    /// Whether it sets a setter's level to `internal` or above, which a declaration lowered to `internal` takes as
    /// redundant or above its getter's.
    fileprivate var setsSetterAtInternalOrAbove: Bool {
        detail == "set" && ["internal", "package", "public", "open"].contains(name)
    }
}
