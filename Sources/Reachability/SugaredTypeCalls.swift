import IndexStoreReader
import SourceFacts

extension StoreModel {
    /// Adds each call of a first-party initializer through a type written in sugar that the store records no reference
    /// to, as a reference to every first-party initializer of the type the sugar makes whose parameters take the call's
    /// arguments, written where the store records the reference to the type the sugar wraps, in the declaration it is
    /// attributed to.
    ///
    /// The store records nothing of the initializer for `T?(…)`, nor for `[T]` or `[K: V]` in parentheses
    /// (`swiftc` 6.4.2); `T?.init(…)`, `Optional<T>(…)` and a typealias's name it records as calls.
    mutating func addSugaredTypeCalls(_ files: [FileFacts], _ declarations: [[Declaration]]) {
        var places: Set<FilePosition> = []
        for (file, facts) in files.enumerated() {
            for call in facts.sugaredTypeCalls where call.arguments != nil {
                places.insert(FilePosition(file: file, position: call.position))
                if let wrapped = call.wrappedType {
                    places.insert(FilePosition(file: file, position: wrapped))
                }
            }
        }
        guard !places.isEmpty else {
            return
        }
        var recorded: [Location: [(target: SymbolID, user: SymbolID?)]] = [:]
        func isAtAPlace(_ location: Location) -> Bool {
            records[location.record].file.map { places.contains(FilePosition(file: $0, position: location.position)) }
                ?? false
        }
        for use in uses where isAtAPlace(use.location) {
            recorded[use.location, default: []].append((use.target, use.user))
        }
        for reference in unattributedReferences where isAtAPlace(reference.location) {
            recorded[reference.location, default: []].append((reference.target, nil))
        }
        var recordsOfFile: [FileID: [RecordID]] = [:]
        for (id, record) in records.enumerated() {
            if let file = record.file {
                recordsOfFile[file, default: []].append(id)
            }
        }

        let initializers = sugaredTypeInitializers()
        for (file, facts) in files.enumerated() {
            for call in facts.sugaredTypeCalls {
                guard let arguments = call.arguments, let wrapped = call.wrappedType else {
                    continue
                }
                let called = initializers[call.sugar, default: []].filter { id in
                    declarations[id].contains { $0.parameters.take(arguments) }
                }
                for record in recordsOfFile[file, default: []] {
                    let atType = Location(record: record, line: call.position.line, column: call.position.column)
                    let atWrapped = Location(record: record, line: wrapped.line, column: wrapped.column)
                    let isRecorded = recorded[atType, default: []].contains { reference in
                        symbols[reference.target].info.kind == .constructor
                    }
                    guard !isRecorded else {
                        continue
                    }
                    let users = Set(
                        recorded[atWrapped, default: []].filter { reference in
                            Self.typeKinds.contains(symbols[reference.target].info.kind)
                        }.map(\.user))
                    for user in users {
                        for initializer in called {
                            addReference(to: initializer, at: atWrapped, by: user)
                        }
                    }
                }
            }
        }
    }

    private static let typeKinds: Set<SymbolKind> = [.struct, .class, .enum, .protocol, .typealias]

    /// The first-party initializers of the type each sugar makes: those its extensions declare, and those the
    /// extensions of the protocols it conforms to declare.
    private func sugaredTypeInitializers() -> [SugaredTypeCall.Sugar: [SymbolID]] {
        let conformances = Conformances(self)
        var initializers: [SugaredTypeCall.Sugar: [SymbolID]] = [:]
        for (sugar, usr) in [(SugaredTypeCall.Sugar.optional, "s:Sq"), (.array, "s:Sa"), (.dictionary, "s:SD")] {
            guard let type = symbol(withUSR: usr) else {
                continue
            }
            let protocols = Set(conformances.protocols(of: type))
            initializers[sugar] = symbols.indices.filter { id in
                guard symbols[id].isDefined, symbols[id].info.kind == .constructor, let parent = symbols[id].parent,
                    symbols[parent].info.kind == .extension, let extended = symbols[parent].extendedType
                else {
                    return false
                }
                return extended == type || protocols.contains(extended)
            }
        }
        return initializers
    }
}

extension [Parameter] {
    /// Whether a call can pass `arguments` to these parameters: each argument to the next parameter its label names,
    /// or the first trailing closure to any, a parameter with a default value taking none and a variadic one any number
    /// of arguments, those after its first unlabeled.
    fileprivate func take(_ arguments: [SugaredTypeCall.Argument]) -> Bool {
        take(arguments[...], from: self[...])
    }

    private func take(
        _ arguments: ArraySlice<SugaredTypeCall.Argument>, from parameters: ArraySlice<Parameter>
    ) -> Bool {
        guard let parameter = parameters.first else {
            return arguments.isEmpty
        }
        let rest = parameters.dropFirst()
        if parameter.arity != .one, take(arguments, from: rest) {
            return true
        }
        guard let first = arguments.first, first == .trailingClosure || first == .labeled(parameter.label) else {
            return false
        }
        var remaining = arguments.dropFirst()
        while parameter.arity == .any, remaining.first == .labeled(nil), !take(remaining, from: rest) {
            remaining = remaining.dropFirst()
        }
        return take(remaining, from: rest)
    }
}
