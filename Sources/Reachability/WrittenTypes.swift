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
    /// For each file, the positions of `referenced`, sorted.
    private let referencePositions: [[Position]]
    /// For each file, the positions of `referenced` at which the records of two of its compilations reference different
    /// symbols.
    private let differing: [Set<Position>]
    /// For each file, the types and extensions the store defines at each position.
    private let declaredTypes: [[Position: [SymbolID]]]
    /// For each type, the extensions of it that declare a conformance.
    let conformingExtensions: [SymbolID: [SymbolID]]

    init(_ model: StoreModel, _ declarations: [[Declaration]]) {
        self.model = model
        self.declarations = declarations
        var referenced = [[Position: [SymbolID]]](repeating: [:], count: model.files.count)
        var byRecord = [[Position: [RecordID: Set<SymbolID>]]](repeating: [:], count: model.files.count)
        let references =
            model.uses.lazy.map { ($0.target, $0.location) }
            + model.unattributedReferences.lazy.map { ($0.target, $0.location) }
        for (target, location) in references {
            if let file = model.records[location.record].file {
                referenced[file][location.position, default: []].append(target)
                byRecord[file][location.position, default: [:]][location.record, default: []].insert(target)
            }
        }
        self.referenced = referenced
        referencePositions = referenced.map { $0.keys.sorted() }
        differing = byRecord.map { positions in Set(positions.filter { Set($0.value.values).count > 1 }.keys) }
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

    /// The symbols the store records a reference to in `ranges` of `file`, by position.
    func references(in ranges: [Range<Position>], of file: FileID) -> [(position: Position, targets: [SymbolID])] {
        let positions = referencePositions[file]
        return ranges.flatMap { range in
            var low = 0
            var high = positions.count
            while low < high {
                let middle = (low + high) / 2
                if positions[middle] < range.lowerBound {
                    low = middle + 1
                } else {
                    high = middle
                }
            }
            return positions[low...].prefix { $0 < range.upperBound }.map { ($0, referenced[file][$0]!) }
        }
    }

    /// The declarations one of whose modules declares `member`, named in `file` where the store records nothing, or why
    /// the source does not show them.
    ///
    /// None for an element of a tuple whose type the source writes. On a value of a struct, class, enum or actor whose
    /// type the source writes, or on the type itself, the member is one the compiler synthesizes, as the file's records
    /// reference every member a declaration writes; only the type's own file or an extension declaring a conformance
    /// makes the compiler synthesize one. So the declarers are the type, the extensions declaring its conformances, and
    /// for a class the same of each superclass, as far as records the scan reads define them. A member a
    /// `@dynamicMemberLookup` subscript reaches is another type's, which the store does not show: where it records the
    /// subscript at a member access's `.`, and anywhere in a key path, where it records none.
    func declarers(of member: MemberName, in file: FileID) -> MemberDeclarers {
        switch member.access {
        case .dot(let dot, let base):
            guard !isRecorded(dot, in: file) else {
                return .unshown(.dynamicMember)
            }
            let type = resolved(base, in: file)
            switch type {
            case .nominal(let nominal)?:
                return declarers(ofMembersOf: nominal).map(MemberDeclarers.declarers) ?? .unshown(.unreadClass)
            case .differing?:
                return .unshown(.differingDeclarations)
            case .rebound?:
                return .unshown(.rebound)
            case .unrecorded?:
                return .unshown(.unrecordedBase)
            case .written?, nil:
                return element(named: member.name, of: type) == nil ? .unshown(.unwrittenType) : .declarers([])
            }
        case .keyPathComponent(let base):
            return element(named: member.name, of: resolved(base, in: file)) == nil
                ? .unshown(.keyPathComponent) : .declarers([])
        case .unqualified(let types):
            var found: Set<SymbolID> = []
            for position in types {
                guard let type = declaredType(at: position, in: file) else {
                    return .unshown(.unshownType)
                }
                guard let members = declarers(ofMembersOf: type) else {
                    return .unshown(.unreadClass)
                }
                found.formUnion(members)
            }
            return .declarers(found)
        }
    }

    /// The structs, classes, enums and protocols the store records a reference to in the type the typealias `symbol`
    /// names, and in that of each typealias it names, with the struct or enum `Self` names in one: every one a type the
    /// typealias spells names, but the generic parameters it substitutes, a protocol's `Self`, and the types a
    /// typealias outside the files the scan reads names.
    func namedTypes(ofTypealias symbol: SymbolID) -> Set<SymbolID> {
        var named: Set<SymbolID> = []
        var aliases: Set<SymbolID> = [symbol]
        var pending = [symbol]
        while let alias = pending.popLast() {
            let written = zip(model.symbols[alias].definitions.filter { !$0.isImplicit }, declarations[alias])
            for (definition, declaration) in written {
                guard let range = declaration.typeRange else {
                    continue
                }
                if declaration.typeNames.contains("Self"), let parent = model.symbols[alias].parent {
                    let type = model.symbols[parent].extendedType ?? parent
                    if [.struct, .enum].contains(model.symbols[type].info.kind) {
                        named.insert(type)
                    }
                }
                for target in references(in: [range], of: definition.file).flatMap(\.targets) {
                    switch model.symbols[target].info.kind {
                    case .struct, .class, .enum, .protocol:
                        named.insert(target)
                    case .typealias where aliases.insert(target).inserted:
                        pending.append(target)
                    default:
                        break
                    }
                }
            }
        }
        return named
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
    /// struct, class, enum or actor. Or why it shows none: a declaration of what the type is named on differs between
    /// the compilations of its file, an `#if` block may rebind the name it is named by, or the store records nothing
    /// where the code names it, as at a local type.
    private enum Resolved {
        case written(TypeEvidence, FileID)
        case nominal(SymbolID)
        case differing
        case rebound
        case unrecorded

        /// Whether it says why the source shows no type, which every type read through it inherits.
        var isUnsettled: Bool {
            switch self {
            case .differing, .rebound, .unrecorded: true
            case .written, .nominal: false
            }
        }
    }

    /// The type `evidence` shows; `nil` where the source shows none and nothing says why.
    private func resolved(_ evidence: TypeEvidence, in file: FileID) -> Resolved? {
        switch evidence {
        case .tuple, .optional, .array:
            return .written(evidence, file)
        case .named(let position):
            return isRecorded(position, in: file) ? type(at: position, in: file) : .unrecorded
        case .variable(let position):
            return isRecorded(position, in: file) ? value(at: position, in: file) : .unrecorded
        case .result(let position):
            return isRecorded(position, in: file) ? writtenType(at: position, in: file, of: .function) : .unrecorded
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
            let resolvedBase = resolved(base, in: file)
            if let resolvedBase, resolvedBase.isUnsettled {
                return resolvedBase
            }
            return element(named: member.name, of: resolvedBase).flatMap { resolved($0.type, in: $0.file) }
        case .unwrapped(let optional):
            let resolvedOptional = resolved(optional, in: file)
            if let resolvedOptional, resolvedOptional.isUnsettled {
                return resolvedOptional
            }
            guard case .written(.optional(let wrapped), let optionalFile)? = resolvedOptional else {
                return nil
            }
            return resolved(wrapped, in: optionalFile)
        case .element(let array):
            let resolvedArray = resolved(array, in: file)
            if let resolvedArray, resolvedArray.isUnsettled {
                return resolvedArray
            }
            guard case .written(.array(let element), let arrayFile)? = resolvedArray else {
                return nil
            }
            return resolved(element, in: arrayFile)
        case .metatype(let instance):
            return nominal(resolved(instance, in: file))
        case .rebound:
            return .rebound
        case .unknown:
            return nil
        }
    }

    /// The type named at `position` in `file`: the struct, class, enum or actor the store records a reference to
    /// there, or the type the typealias it records one to names.
    private func type(at position: Position, in file: FileID) -> Resolved? {
        guard !differing[file].contains(position) else {
            return .differing
        }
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

    /// `type` where it is a struct, class, enum or actor, or says why the source shows none.
    private func nominal(_ type: Resolved?) -> Resolved? {
        switch type {
        case .nominal?, .differing?, .rebound?, .unrecorded?: type
        case .written?, nil: nil
        }
    }

    /// What the type written for the declaration of `kind` the store records a reference to at `position` in `file`
    /// shows: the store records one symbol there, or one in each of several compilations, and each has one written
    /// declaration, which all agree on the type. Where the compilations of the file reference different symbols there,
    /// or one symbol each declared apart, their declarations differ.
    private func writtenType(at position: Position, in file: FileID, of kind: Declaration.Kind) -> Resolved? {
        guard !differing[file].contains(position) else {
            return .differing
        }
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
            guard declarations.count < 2 else {
                return .differing
            }
            guard let declaration = declarations.first else {
                return nil
            }
            written.insert(declaration)
        }
        guard written.count == 1, let only = written.first, only.kind == kind else {
            return nil
        }
        // A written type names generic parameters where the store records nothing.
        let type = resolved(only.type, in: only.file)
        if case .unrecorded? = type {
            return nil
        }
        return type
    }

    private struct WrittenDeclaration: Hashable {
        let file: FileID
        let kind: Declaration.Kind
        let type: TypeEvidence
    }
}

/// What the source shows of the declarations a member named where the store records nothing can belong to.
enum MemberDeclarers: Equatable {
    /// One of whose modules declares it: none for an element of a tuple.
    case declarers(Set<SymbolID>)
    /// The source does not show them, for this reason.
    case unshown(UnshownDeclarers)

    /// The declarers, where the source shows them.
    var known: Set<SymbolID>? {
        if case .declarers(let declarers) = self { declarers } else { nil }
    }
}

/// Why the source does not show which declarations a member named where the store records nothing can belong to.
enum UnshownDeclarers: Equatable {
    /// After a `.` the store records a dynamic member subscript at.
    case dynamicMember
    /// After a `.`, on a value a declaration of which differs between the compilations of its file.
    case differingDeclarations
    /// After a `.`, on a name an `#if` block may rebind.
    case rebound
    /// After a `.`, on a value named where the store records nothing, as a local type's is.
    case unrecordedBase
    /// In a key path, on anything but a tuple type with an element of the name.
    case keyPathComponent
    /// On a class, or unqualified in one, whose superclasses the store does not show every one of.
    case unreadClass
    /// Unqualified, in a declaration the store shows no one struct, class, enum or actor at.
    case unshownType
    /// After a `.`, on a value whose type the source does not show as a struct, class, enum, actor or tuple.
    case unwrittenType
}
