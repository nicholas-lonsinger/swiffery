import IndexStoreReader
import SourceFacts

/// The named parameters of first-party functions that their bodies do not use and that can go, from the function and
/// its callers, with no change in behaviour.
///
/// A parameter is judged when the store defines it, which it does wherever the build compiles its declaration, and
/// the declaration is a function, initializer or subscript with a body, other than a member of a type declared in a
/// body: the store records no symbol for that member, so nothing tells what it witnesses or overrides. A parameter
/// written `_` is unused by declaration. A closure's, an enumeration case's and an accessor's are never judged: an
/// accessor receives its property's value whatever it names it. The store records neither a local function nor its
/// calls, so how one is used comes from the source.
struct UnusedParameters {
    /// The specifiers that make a parameter do work unread: `isolated` runs the function in the isolation of the
    /// parameter's value, and `consuming` ends the value's lifetime in the call, which for a noncopyable value runs
    /// its deinitializer there.
    static let specifiersThatDoWork: Set<String> = ["isolated", "consuming"]

    /// The standard library's functions that stop the program, as a body names them.
    static let traps: Set<String> = [
        "fatalError", "preconditionFailure", "Swift.fatalError", "Swift.preconditionFailure",
    ]

    /// A function whose parameters are judged.
    private struct Function {
        let file: FileID
        /// Its declaration, by index in its file's declarations.
        let declaration: Int
        /// The declarations whose being reached means the function is: its own symbols, or for a local function,
        /// which has none, those of the declaration it is written in.
        let owners: [SymbolID]
        /// Whether code that runs refers to it: `false` only for a local function nothing calls.
        let isReferenced: Bool
    }

    /// A judged parameter its function's body does not use.
    private struct Unread {
        /// Its function, by index in `functions`.
        let function: Int
        let parameter: Parameter
        let name: String
        /// Whether the compiled code alone shows that it cannot go, whatever the scan reaches and whatever directives
        /// say.
        let cannotGo: Bool
        /// The clauses this store did not compile whose code names its function, and so may fix its signature.
        let mayBeFixedBy: Set<ClauseID>
        /// Whether an `ignore:parameters` directive on its function names it.
        let isNamed: Bool

        /// Whether the code alone, compiled or not, may keep it.
        var isKept: Bool {
            cannotGo || !mayBeFixedBy.isEmpty
        }
    }

    private let codebase: Codebase
    private let functions: [Function]
    /// The functions by file and declaration index.
    private let functionAt: [FileID: [Int: Int]]
    private let unread: [Unread]
    /// Where each judged parameter its function's body uses is, by its function's file.
    private let read: [(file: FileID, position: Position)]

    /// - Parameter namedInUncompiledCode: The declarations that code this store did not compile may name, each with the
    ///   clauses that may.
    init(_ codebase: Codebase, namedInUncompiledCode: [SymbolID: Set<ClauseID>]) {
        self.codebase = codebase
        let model = codebase.model
        let fixed = Self.signaturesFixedElsewhere(codebase)
        var defined = [[Position: [SymbolID]]](repeating: [:], count: model.files.count)
        for (id, symbol) in model.symbols.enumerated() where symbol.info.kind == .parameter {
            for definition in symbol.definitions where !definition.isImplicit {
                defined[definition.file][definition.location.position, default: []].append(id)
            }
        }

        var functions: [Function] = []
        var functionAt: [FileID: [Int: Int]] = [:]
        var unread: [Unread] = []
        var read: [(file: FileID, position: Position)] = []
        for (file, facts) in codebase.files.enumerated() {
            for (index, declaration) in facts.declarations.enumerated() where facts.isJudgeable(index) {
                let owners = declaration.parameters.flatMap { defined[file][$0.position] ?? [] }
                    .compactMap { model.symbols[$0].parent }
                guard !owners.isEmpty else {
                    continue
                }
                let function = functions.count
                functions.append(
                    Function(
                        file: file, declaration: index, owners: owners,
                        isReferenced: declaration.scope != .localFunction(.unreferenced)))
                functionAt[file, default: [:]][index] = function

                let named = facts.directives.flatMap { directive -> [String] in
                    guard case .parameters(let names, let declarations) = directive.effect, declarations.contains(index)
                    else {
                        return []
                    }
                    return names
                }
                let isOwnSignature: Bool
                let mayBeFixedBy: Set<ClauseID>
                switch declaration.scope {
                case .localFunction(let use):
                    (isOwnSignature, mayBeFixedBy) = (use != .asValue, [])
                case .outsideCode, .inCode:
                    isOwnSignature = !owners.contains { fixed[$0] }
                    mayBeFixedBy = owners.reduce(into: []) { $0.formUnion(namedInUncompiledCode[$1, default: []]) }
                }
                let typeParameters = Self.typeParametersChosenByCall(of: declaration, owners, codebase)
                let isStub =
                    if case .onlyCall(let callee) = declaration.body { Self.traps.contains(callee) } else { false }
                for parameter in declaration.parameters where defined[file][parameter.position] != nil {
                    guard parameter.isUsed == false, let name = parameter.name else {
                        if parameter.isUsed == true {
                            read.append((file, parameter.position))
                        }
                        continue
                    }
                    let cannotGo =
                        !isOwnSignature || !Self.specifiersThatDoWork.isDisjoint(with: parameter.specifiers)
                        || parameter.isWrapped
                        || Self.choosesGenericParameter(parameter, of: declaration, typeParameters: typeParameters)
                        || isStub
                    unread.append(
                        Unread(
                            function: function, parameter: parameter, name: name, cannotGo: cannotGo,
                            mayBeFixedBy: mayBeFixedBy, isNamed: named.contains(name)))
                }
            }
        }
        self.functions = functions
        self.functionAt = functionAt
        self.unread = unread
        self.read = read
    }

    /// For each symbol, whether something the store compiled other than its own declaration fixes its signature: it
    /// overrides or witnesses a declaration, or implements a requirement by default; a written declaration, or a member
    /// of a class declared in a body, overrides it; the compiler calls it, as the implicit references the store records
    /// and the calls an attribute of its type makes show; its operator's fixity fixes how many operands it takes; or
    /// code passes it as a value, whose type the receiver decides. A `#selector` names a method without fixing its
    /// parameters: the selector changes with them. The store records a call through a type written in sugar, as
    /// `[Int](repeating: 0, count: 2)` or `[Int].init(repeating: 0, count: 2)`, as a reference to the initializer at
    /// the type, without the call role.
    private static func signaturesFixedElsewhere(_ codebase: Codebase) -> [Bool] {
        let model = codebase.model
        var fixed = [Bool](repeating: false, count: model.symbols.count)
        var overriddenBelow: [SymbolID: Set<String>] = [:]
        for subclass in codebase.localSubclasses {
            let overrides = subclass.members.filter { member in
                member.modifiers.contains { ["override", "required"].contains($0.name) }
            }.map(\.signature)
            for type in sequence(first: subclass.superclass, next: model.superclass(of:)) {
                overriddenBelow[type, default: []].formUnion(overrides)
            }
        }
        let operators: Set<SymbolSubkind> = [.swiftPrefixOperator, .swiftPostfixOperator, .swiftInfixOperator]
        for (id, symbol) in model.symbols.enumerated() {
            if !symbol.isImplicit {
                symbol.bases.forEach { fixed[$0] = true }
            }
            guard symbol.isDefined else {
                continue
            }
            let isOverriddenInABody =
                model.enclosingType(of: id).flatMap { overriddenBelow[$0] }?.contains(symbol.info.name) == true
            if !symbol.bases.isEmpty || isOverriddenInABody || symbol.isReferencedImplicitly
                || operators.contains(symbol.info.subkind)
                || Rules.unrecordedAttributeCaller(of: id, codebase) != nil
            {
                fixed[id] = true
            }
        }
        for reference in model.nonCallReferences {
            let file = model.records[reference.location.record].file
            let position = reference.location.position
            let isTakenAsValue = file.map { file in
                let facts = codebase.files[file]
                return !facts.selectors.contains { $0.contains(position) }
                    && !facts.sugaredTypeCalls.contains { $0.position == position }
            }
            if isTakenAsValue != false {
                fixed[reference.target] = true
            }
        }
        return fixed
    }

    /// Whether `parameter` is how a call of `declaration` chooses a generic parameter: one of the function's own that
    /// its type alone of the signature names, or one of `typeParameters` whose metatype it is, named nowhere else in
    /// the signature.
    private static func choosesGenericParameter(
        _ parameter: Parameter, of declaration: Declaration, typeParameters: [String]
    ) -> Bool {
        let elsewhere = Set(
            declaration.resultTypeNames
                + declaration.parameters.filter { $0.position != parameter.position }.flatMap(\.typeNames))
        return parameter.typeNames.contains { declaration.genericParameters.contains($0) && !elsewhere.contains($0) }
            || typeParameters.contains { parameter.type == "\($0).Type" && !elsewhere.contains($0) }
    }

    /// The generic parameters of the types around `declaration` that a call of it chooses, written on the type without
    /// them: an initializer's, or a static or class member's, whose call is on the type.
    private static func typeParametersChosenByCall(
        of declaration: Declaration, _ owners: [SymbolID], _ codebase: Codebase
    ) -> [String] {
        let isCalledOnItsType =
            declaration.kind == .initializer || declaration.modifiers.contains { ["static", "class"].contains($0.name) }
        guard declaration.scope == .outsideCode, isCalledOnItsType else {
            return []
        }
        var names: [String] = []
        for owner in owners {
            var type = codebase.model.enclosingType(of: owner)
            while let enclosing = type {
                names += codebase.declarations[enclosing].flatMap(\.genericParameters)
                type = codebase.model.enclosingType(of: enclosing)
            }
        }
        return names
    }

    /// Whether `function`'s parameters are judged in a scan that reaches what `reached` shows alive: it is used, and
    /// for a local function, so is the declaration it is written in.
    private func isUsed(_ function: Function, reached: AlivenessView) -> Bool {
        function.isReferenced && function.owners.contains(where: reached.isKeptAlive)
    }

    /// Whether a scan that reaches what `reached` shows alive and honours `ignores`, and the `ignore:parameters`
    /// directives when `honouringNames`, reports `parameter`.
    private func isReported(
        _ parameter: Unread, reached: AlivenessView, ignores: [Ignore], honouringNames: Bool
    ) -> Bool {
        let function = functions[parameter.function]
        return !parameter.isKept && isUsed(function, reached: reached)
            && !ignores.isCovering(parameter.parameter.position, in: function.file)
            && !(honouringNames && parameter.isNamed)
    }

    /// The parameters reported by a scan that reaches what `reached` shows alive and honours `ignores`, and every
    /// `ignore:parameters` directive when `honouringNames`, by index in `unread`.
    func reported(reached: AlivenessView, ignores: [Ignore], honouringNames: Bool) -> Set<Int> {
        Set(
            unread.indices.filter {
                isReported(unread[$0], reached: reached, ignores: ignores, honouringNames: honouringNames)
            })
    }

    /// What a scan that reaches what `reached` shows alive and honours `ignores` and every `ignore:parameters`
    /// directive shows of each judged parameter: one it reports is unneeded; one whose body uses it is needed; one the
    /// compiled code alone shows cannot go, or that a directive keeps out of the report, is not judged; one only code
    /// this store did not compile may keep is undecided, with what the report would call it were the function used
    /// and that code not there. An unread parameter of a function that is not used is none of these, as nothing this
    /// build compiles needs it or would report it.
    func verdicts(reached: AlivenessView, ignores: [Ignore]) -> [PathPosition: Need] {
        var verdicts: [PathPosition: Need] = [:]
        for (file, position) in read {
            verdicts[place(file, position)] = .needed
        }
        for parameter in unread {
            let function = functions[parameter.function]
            let place = place(function.file, parameter.parameter.position)
            let declaration = codebase.files[function.file].declarations[function.declaration]
            let subject = "parameter '\(parameter.name)' of '\(declaration.signature)'"
            let isUsed = isUsed(function, reached: reached)
            if parameter.cannotGo || parameter.isNamed
                || ignores.isCovering(parameter.parameter.position, in: function.file)
            {
                verdicts[place] = .notJudged
            } else if !parameter.mayBeFixedBy.isEmpty {
                verdicts[place] = .undecided(
                    subject: isUsed ? subject : nil, by: Set(parameter.mayBeFixedBy.map(codebase.place(of:))))
            } else if isUsed {
                verdicts[place] = .unneeded(subject)
            }
        }
        return verdicts
    }

    /// For each name of an `ignore:parameters` directive, as the subject of the finding that reports it: superfluous
    /// when the directive is on declarations none of whose parameters is ever judged, or when the name's parameter, in
    /// a scan that reaches what `reached` shows alive and honours `ignores`, is judged and is one its body uses or the
    /// code alone shows cannot go; needed when it is judged and neither. A name whose function is unused or ignored is
    /// not judged, as its parameters are not.
    ///
    /// Whether a parameter is ever judged, whether its body uses it and what the code alone shows depend on no
    /// directive, so every superfluous name can go at once without changing the report.
    func nameVerdicts(reached: AlivenessView, ignores: [Ignore]) -> [IgnoreSite: IgnoreVerdict] {
        var verdicts: [IgnoreSite: IgnoreVerdict] = [:]
        for (file, facts) in codebase.files.enumerated() {
            for directive in facts.directives {
                guard case .parameters(let names, let declarations) = directive.effect else {
                    continue
                }
                let isNeverJudged = !declarations.contains(where: facts.isJudgeable)
                let used = declarations.compactMap { functionAt[file]?[$0] }.filter {
                    isUsed(functions[$0], reached: reached)
                }
                for name in names {
                    let judged = used.filter { function in
                        facts.declarations[functions[function].declaration].parameters.contains { parameter in
                            parameter.name == name && !ignores.isCovering(parameter.position, in: file)
                        }
                    }
                    guard isNeverJudged || !judged.isEmpty else {
                        continue
                    }
                    let isNeeded = unread.contains { parameter in
                        judged.contains(parameter.function) && parameter.name == name && !parameter.isKept
                    }
                    let site = IgnoreSite(
                        place: place(file, directive.position), subject: "parameter '\(name)' in \(directive.text)")
                    verdicts[site] = isNeeded ? .needed : .superfluous
                }
            }
        }
        return verdicts
    }

    private func place(_ file: FileID, _ position: Position) -> PathPosition {
        PathPosition(path: codebase.model.files[file].path, position)
    }
}

extension [Ignore] {
    /// Whether one of these covers code written at `position` in `file`.
    fileprivate func isCovering(_ position: Position, in file: FileID) -> Bool {
        contains { $0.file == file && $0.covers(position) }
    }
}

extension FileFacts {
    /// Whether the parameters of the declaration at `index` can be judged: it is a function, initializer or subscript
    /// with a body, and not a member of a type declared in a body.
    fileprivate func isJudgeable(_ index: Int) -> Bool {
        let declaration = declarations[index]
        guard [.function, .initializer, .subscript].contains(declaration.kind), declaration.body != .none else {
            return false
        }
        guard declaration.isLocal, let parent = declaration.parent else {
            return true
        }
        return ![.class, .struct, .enum, .actor].contains(declarations[parent].kind)
    }
}

extension Declaration {
    /// The name and argument labels, as the store spells a function's name: `fetch(id:)`, `subscript(_:)`.
    fileprivate var signature: String {
        "\(name)(\(parameters.map { ($0.label ?? "_") + ":" }.joined()))"
    }
}
