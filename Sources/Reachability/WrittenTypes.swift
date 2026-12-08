import IndexStoreReader
import SourceFacts

/// What the first-party files write of the types of the values code names members on, read through the declarations
/// the store records references to, as far as it tells which declarations a member the store records nothing at can
/// belong to.
///
/// The store records nothing where code names a tuple's element, nor where it names a member the compiler synthesizes
/// for a type of another module, as `rawValue`; what tells the two apart is the type of the value it is named on.
struct WrittenTypes {
    private let model: StoreModel
    /// For each symbol, the declarations its definitions are written as, as `Codebase.declarations`.
    private let declarations: [[Declaration]]
    /// For each file, the symbols the store records a reference to at each position.
    private let referenced: [[Position: [SymbolID]]]
    /// For each file, the types and extensions the store defines at each position.
    private let declaredTypes: [[Position: [SymbolID]]]
    /// For each type, the extensions of it that declare a conformance.
    let conformingExtensions: [SymbolID: [SymbolID]]

    init(_ model: StoreModel, _ declarations: [[Declaration]]) {
        self.model = model
        self.declarations = declarations
        var referenced = [[Position: [SymbolID]]](repeating: [:], count: model.files.count)
        let references =
            model.uses.lazy.map { ($0.target, $0.location) }
            + model.unattributedReferences.lazy.map { ($0.target, $0.location) }
        for (target, location) in references {
            if let file = model.records[location.record].file {
                referenced[file][location.position, default: []].append(target)
            }
        }
        self.referenced = referenced
        var declaredTypes = [[Position: [SymbolID]]](repeating: [:], count: model.files.count)
        for (id, symbol) in model.symbols.enumerated()
        where [SymbolKind.struct, .class, .enum, .protocol, .extension].contains(symbol.info.kind) {
            for definition in symbol.definitions where !definition.isImplicit {
                declaredTypes[definition.file][definition.location.position, default: []].append(id)
            }
        }
        self.declaredTypes = declaredTypes
        var conformingExtensions: [SymbolID: [SymbolID]] = [:]
        for (id, symbol) in model.symbols.enumerated() where !symbol.supertypes.isEmpty {
            if let extended = symbol.extendedType {
                conformingExtensions[extended, default: []].append(id)
            }
        }
        self.conformingExtensions = conformingExtensions
    }

    /// Whether the store records a reference at `position` in `file`.
    func isRecorded(_ position: Position, in file: FileID) -> Bool {
        referenced[file][position] != nil
    }

    /// The declarations one of whose modules declares `member`, named in `file` where the store records nothing; `nil`
    /// where the source does not show.
    ///
    /// None for an element of a tuple whose type the source writes. On a value of a struct, class, enum or actor whose
    /// type the source writes, or on the type itself, the member is one the compiler synthesizes, as the file's records
    /// reference every member a declaration writes; only the type's own file or an extension declaring a conformance
    /// makes the compiler synthesize one. So the declarers are the type, the extensions declaring its conformances, and
    /// for a class the same of each superclass, as far as records the scan reads define them. A member a
    /// `@dynamicMemberLookup` subscript reaches is another type's, which the store does not show: where it records the
    /// subscript at a member access's `.`, and anywhere in a key path, where it records none.
    func declarers(of member: MemberName, in file: FileID) -> Set<SymbolID>? {
        switch member.access {
        case .dot(let dot, let base):
            guard !isRecorded(dot, in: file) else {
                return nil
            }
            let type = resolved(base, in: file)
            if case .nominal(let nominal)? = type {
                return declarers(ofMembersOf: nominal)
            }
            return element(named: member.name, of: type) == nil ? nil : []
        case .keyPathComponent(let base):
            return element(named: member.name, of: resolved(base, in: file)) == nil ? nil : []
        case .unqualified(let types):
            var found: Set<SymbolID> = []
            for position in types {
                guard let type = declaredType(at: position, in: file), let members = declarers(ofMembersOf: type) else {
                    return nil
                }
                found.formUnion(members)
            }
            return found
        }
    }

    /// The structs, classes, enums and protocols the store records a reference to in the type the typealias `symbol`
    /// names, or the associated type `symbol` defaults to, and in that of each typealias it names, with the struct or
    /// enum `Self` names in one: every one a type the typealias spells names, but the generic parameters it
    /// substitutes, a protocol's `Self`, and the types a typealias outside the files the scan reads names; and those
    /// typealiases, `symbol` among them.
    func namedTypes(ofTypealias symbol: SymbolID) -> NamedTypes {
        namedTypes(in: [], aliases: [symbol])
    }

    /// The structs, classes, enums and protocols the store records a reference to in `ranges` of `file`, and in the
    /// type each typealias it records one to there names, as `namedTypes(ofTypealias:)` reads it; and those
    /// typealiases.
    func namedTypes(in ranges: [Range<Position>], of file: FileID) -> NamedTypes {
        namedTypes(in: [(file, ranges)], aliases: [])
    }

    private func namedTypes(
        in written: [(file: FileID, ranges: [Range<Position>])], aliases pendingAliases: [SymbolID]
    ) -> NamedTypes {
        var named: Set<SymbolID> = []
        var aliases = Set(pendingAliases)
        var pendingAliases = pendingAliases
        var written = written
        while !written.isEmpty || !pendingAliases.isEmpty {
            if let alias = pendingAliases.popLast() {
                let definitions = model.symbols[alias].definitions.filter { !$0.isImplicit }
                for (definition, declaration) in zip(definitions, declarations[alias]) {
                    guard let range = declaration.typeRange else {
                        continue
                    }
                    if declaration.typeNames.contains("Self"), let parent = model.symbols[alias].parent {
                        let type = model.symbols[parent].extendedType ?? parent
                        if [.struct, .enum].contains(model.symbols[type].info.kind) {
                            named.insert(type)
                        }
                    }
                    written.append((definition.file, [range]))
                }
            }
            while let (file, ranges) = written.popLast() {
                for (position, targets) in referenced[file] where ranges.contains(where: { $0.contains(position) }) {
                    for target in targets {
                        switch model.symbols[target].info.kind {
                        case .struct, .class, .enum, .protocol:
                            named.insert(target)
                        case .typealias where aliases.insert(target).inserted:
                            pendingAliases.append(target)
                        default:
                            break
                        }
                    }
                }
            }
        }
        return NamedTypes(types: named, typealiases: aliases)
    }

    struct NamedTypes {
        let types: Set<SymbolID>
        let typealiases: Set<SymbolID>
    }

    /// The struct, class, enum or actor the store defines, or defines an extension of, at `position` in `file`.
    private func declaredType(at position: Position, in file: FileID) -> SymbolID? {
        let symbols = model.symbols
        let types = Set(
            declaredTypes[file][position, default: []].map { symbols[$0].extendedType ?? $0 })
        guard types.count == 1, let only = types.first,
            [SymbolKind.struct, .class, .enum].contains(symbols[only].info.kind)
        else {
            return nil
        }
        return only
    }

    /// `nil` for a class whose superclasses the store may not show all of: one no record the scan reads defines.
    private func declarers(ofMembersOf type: SymbolID) -> Set<SymbolID>? {
        let symbols = model.symbols
        var declarers: Set<SymbolID> = [type]
        var pending = [type]
        while let type = pending.popLast() {
            declarers.formUnion(conformingExtensions[type, default: []])
            guard symbols[type].info.kind == .class else {
                continue
            }
            guard !symbols[type].definingModules.isEmpty else {
                return nil
            }
            for supertype in symbols[type].supertypes
            where symbols[supertype].info.kind == .class && declarers.insert(supertype).inserted {
                pending.append(supertype)
            }
        }
        return declarers
    }

    /// A type the source shows: a tuple, optional or array type as written, and the file it is written in; or a
    /// struct, class, enum or actor.
    private enum Resolved {
        case written(TypeEvidence, FileID)
        case nominal(SymbolID)
    }

    /// The type `evidence` shows; `nil` where the source shows none `Resolved` holds.
    private func resolved(_ evidence: TypeEvidence, in file: FileID) -> Resolved? {
        switch evidence {
        case .tuple, .optional, .array:
            return .written(evidence, file)
        case .named(let position):
            return type(at: position, in: file)
        case .variable(let position):
            return value(at: position, in: file)
        case .result(let position):
            return writtenType(at: position, in: file, of: .function)
        case .member(let member):
            let base: TypeEvidence
            switch member.access {
            case .dot(let dot, let dotBase):
                if isRecorded(dot, in: file) {
                    return nil
                }
                if isRecorded(member.position, in: file) {
                    return value(at: member.position, in: file)
                }
                base = dotBase
            case .keyPathComponent(let componentBase):
                base = componentBase
            case .unqualified:
                return nil
            }
            return element(named: member.name, of: resolved(base, in: file)).flatMap { resolved($0.type, in: $0.file) }
        case .unwrapped(let optional):
            guard case .written(.optional(let wrapped), let optionalFile)? = resolved(optional, in: file) else {
                return nil
            }
            return resolved(wrapped, in: optionalFile)
        case .element(let array):
            guard case .written(.array(let element), let arrayFile)? = resolved(array, in: file) else {
                return nil
            }
            return resolved(element, in: arrayFile)
        case .metatype(let instance):
            return nominal(resolved(instance, in: file))
        case .unknown:
            return nil
        }
    }

    /// The type named at `position` in `file`: the struct, class, enum or actor the store records a reference to
    /// there, or the type the typealias it records one to names.
    private func type(at position: Position, in file: FileID) -> Resolved? {
        let symbols = Set(referenced[file][position, default: []])
        if symbols.count == 1, let only = symbols.first,
            [SymbolKind.struct, .class, .enum].contains(model.symbols[only].info.kind)
        {
            return .nominal(only)
        }
        return writtenType(at: position, in: file, of: .typealias)
    }

    /// The type of the element `name` labels in `type`, a tuple type, and the file it is written in.
    private func element(named name: String, of type: Resolved?) -> (type: TypeEvidence, file: FileID)? {
        guard case .written(.tuple(let elements), let file)? = type,
            let element = elements.first(where: { $0.label == name })
        else {
            return nil
        }
        return (element.type, file)
    }

    /// The type of the value named at `position` in `file`: the written type of the variable or property the store
    /// records a reference to there, or a struct, class, enum or actor named as a value, whose static members are
    /// declared where its instance members are.
    private func value(at position: Position, in file: FileID) -> Resolved? {
        nominal(type(at: position, in: file)) ?? writtenType(at: position, in: file, of: .variable)
    }

    private func nominal(_ type: Resolved?) -> Resolved? {
        guard case .nominal? = type else {
            return nil
        }
        return type
    }

    /// What the type written for the declaration of `kind` the store records a reference to at `position` in `file`
    /// shows: the store records one symbol there, or one in each of several compilations, and each has one written
    /// declaration, which all agree on the type.
    private func writtenType(at position: Position, in file: FileID, of kind: Declaration.Kind) -> Resolved? {
        // The store records a property's accessor where it records the property.
        let symbols = Set(
            referenced[file][position, default: []].map { symbol in
                model.symbols[symbol].isAccessor ? model.symbols[symbol].parent ?? symbol : symbol
            })
        var written: Set<WrittenDeclaration> = []
        for symbol in symbols {
            let declarations = Set(
                zip(model.symbols[symbol].definitions.filter { !$0.isImplicit }, declarations[symbol]).map {
                    WrittenDeclaration(file: $0.file, kind: $1.kind, type: $1.type)
                })
            guard declarations.count == 1 else {
                return nil
            }
            written.formUnion(declarations)
        }
        guard written.count == 1, let only = written.first, only.kind == kind else {
            return nil
        }
        return resolved(only.type, in: only.file)
    }

    private struct WrittenDeclaration: Hashable {
        let file: FileID
        let kind: Declaration.Kind
        let type: TypeEvidence
    }
}
