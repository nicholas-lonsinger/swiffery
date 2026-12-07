import SourceFacts

/// What the first-party files write of the types of the values code names members on, read through the declarations
/// the store records references to, as far as it tells a labeled tuple's element from a member of a declared type.
///
/// The store records nothing where code names a tuple's element, nor where it names a member the compiler synthesizes
/// for a type of another module, as `rawValue`; what tells the two apart is the type of the value it is named on.
struct WrittenTypes {
    private let codebase: Codebase
    /// For each file, the symbols the store records a reference to at each position.
    private let referenced: [[Position: [SymbolID]]]

    init(_ codebase: Codebase) {
        self.codebase = codebase
        let model = codebase.model
        var referenced = [[Position: [SymbolID]]](repeating: [:], count: codebase.files.count)
        let references =
            model.uses.lazy.map { ($0.target, $0.location) }
            + model.unattributedReferences.lazy.map { ($0.target, $0.location) }
        for (target, location) in references {
            if let file = model.records[location.record].file {
                referenced[file][location.position, default: []].append(target)
            }
        }
        self.referenced = referenced
    }

    /// Whether the store records a reference at `position` in `file`.
    func isRecorded(_ position: Position, in file: FileID) -> Bool {
        referenced[file][position] != nil
    }

    /// Whether `member`, named in `file`, names an element of a tuple whose type the source writes.
    func isTupleElement(_ member: MemberName, in file: FileID) -> Bool {
        guard case .tuple(let elements)? = resolved(member.base, in: file)?.type else {
            return false
        }
        return elements.contains { $0.label == member.name }
    }

    /// The tuple, optional or array type `evidence` shows, and the file the types it holds are written in; `nil` where
    /// the source shows no such type.
    private func resolved(_ evidence: TypeEvidence, in file: FileID) -> (type: TypeEvidence, file: FileID)? {
        switch evidence {
        case .tuple, .optional, .array:
            return (evidence, file)
        case .named(let position):
            return writtenType(at: position, in: file, of: .typealias)
        case .variable(let position):
            return writtenType(at: position, in: file, of: .variable)
        case .result(let position):
            return writtenType(at: position, in: file, of: .function)
        case .member(let base, let name, let position):
            if isRecorded(position, in: file) {
                return writtenType(at: position, in: file, of: .variable)
            }
            guard let base = resolved(base, in: file), case .tuple(let elements) = base.type,
                let element = elements.first(where: { $0.label == name })
            else {
                return nil
            }
            return resolved(element.type, in: base.file)
        case .unwrapped(let optional):
            guard let optional = resolved(optional, in: file), case .optional(let wrapped) = optional.type else {
                return nil
            }
            return resolved(wrapped, in: optional.file)
        case .element(let array):
            guard let array = resolved(array, in: file), case .array(let element) = array.type else {
                return nil
            }
            return resolved(element, in: array.file)
        case .unknown:
            return nil
        }
    }

    /// What the type written for the one declaration of `kind` the store records a reference to at `position` in
    /// `file` shows.
    private func writtenType(
        at position: Position, in file: FileID, of kind: Declaration.Kind
    ) -> (type: TypeEvidence, file: FileID)? {
        let model = codebase.model
        let written = Set(referenced[file][position, default: []]).flatMap { symbol in
            zip(model.symbols[symbol].definitions.filter { !$0.isImplicit }, codebase.declarations[symbol])
                .filter { $1.kind == kind }.map { (type: $1.type, file: $0.file) }
        }
        guard written.count == 1, let only = written.first else {
            return nil
        }
        return resolved(only.type, in: only.file)
    }
}
