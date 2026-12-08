internal import SwiftSyntax

/// Resolves each unqualified name a tree's code refers to against the names visible where it is written, and keeps
/// the parameters and local functions some name resolves to, the names that may name a member of a type they are
/// written in, and what the code shows of the type of each value a member is named on.
///
/// A binding an `#if` clause among statements makes is visible after the block too, where under some configurations
/// the name keeps the binding it had before the block: a name counts as a use of a parameter or a local function when
/// it refers to it under any configuration, and its type is shown only where every configuration agrees.
final class NameUsage: SyntaxVisitor {
    private let locations: Locations
    /// The `FunctionParameterSyntax` and `AccessorParametersSyntax` nodes some name refers to.
    private(set) var usedParameters: Set<SyntaxIdentifier> = []
    /// For each `MemberAccessExprSyntax` and `KeyPathPropertyComponentSyntax` node, what the code shows of the type of
    /// the value it names its member on.
    private(set) var memberBases: [SyntaxIdentifier: TypeEvidence] = [:]
    /// The `DeclReferenceExprSyntax` and `IdentifierTypeSyntax` nodes of the unqualified names that may name a member of
    /// a type they are written in: no binding visible there hides one under every configuration.
    private(set) var unboundNames: Set<SyntaxIdentifier> = []
    /// The `FunctionDeclSyntax` nodes of the local functions, those declared as statements of code.
    private var localFunctions: Set<SyntaxIdentifier> = []

    private enum Binding {
        case parameter(SyntaxIdentifier, TypeEvidence)
        /// The local functions of one name a scope declares.
        case localFunctions([SyntaxIdentifier])
        /// A type, a generic parameter, or a function declared outside code: what the index records at a reference to
        /// it tells what it is.
        case declaration
        /// Any other binding: a variable, a pattern's name.
        case value(TypeEvidence)
        /// After an `#if` block among statements, a name some clause binds: each clause's binding, and the one before
        /// the block.
        case configured([Binding])

        /// Whether it binds a value, whose type the code around it shows, rather than a declaration the index records.
        var isValue: Bool {
            switch self {
            case .parameter, .value: true
            case .localFunctions, .declaration: false
            case .configured(let bindings): bindings.contains(where: \.isValue)
            }
        }

        /// Whether the name refers to it rather than to a member of a type it is written in, under every
        /// configuration: those an `#if` block's clauses leave out may leave the name to the member.
        var hidesMembers: Bool {
            switch self {
            case .parameter, .value, .localFunctions, .declaration: true
            case .configured: false
            }
        }
    }

    /// The local functions each local function's code refers to, under `nil` those that code outside every local
    /// function does: as the function a call calls, and otherwise.
    private var calls: [SyntaxIdentifier?: Set<SyntaxIdentifier>] = [:]
    private var values: [SyntaxIdentifier?: Set<SyntaxIdentifier>] = [:]
    /// The local functions whose bodies the walk is inside, innermost last.
    private var enclosingLocalFunctions: [SyntaxIdentifier] = []

    /// The names bound by each enclosing scope, innermost last.
    private var scopes: [[String: Binding]] = []
    /// The first scope visible from here: a type declaration sees none of the scopes around it.
    private var firstVisibleScope = 0
    private var enclosingFirstVisibleScopes: [Int] = []

    init(_ tree: SourceFileSyntax, _ locations: Locations) {
        self.locations = locations
        super.init(viewMode: .sourceAccurate)
        walk(tree)
    }

    /// How code that runs refers to each local function, by its `FunctionDeclSyntax` node.
    var localFunctionUses: [SyntaxIdentifier: Declaration.LocalFunctionUse] {
        var referenced: Set<SyntaxIdentifier?> = [nil]
        var pending: [SyntaxIdentifier?] = [nil]
        while let context = pending.popLast() {
            for function in calls[context, default: []].union(values[context, default: []])
            where referenced.insert(function).inserted {
                pending.append(function)
            }
        }
        let asValues = referenced.reduce(into: Set<SyntaxIdentifier>()) { $0.formUnion(values[$1, default: []]) }
        var uses: [SyntaxIdentifier: Declaration.LocalFunctionUse] = [:]
        for function in localFunctions {
            uses[function] = asValues.contains(function) ? .asValue : referenced.contains(function) ? .called : .unreferenced
        }
        return uses
    }

    // MARK: Scopes

    /// Returns the names the scope bound.
    @discardableResult
    private func withScope(_ names: [String: Binding] = [:], _ body: () -> Void) -> [String: Binding] {
        scopes.append(names)
        body()
        return scopes.removeLast()
    }

    private func bind(_ names: [(String, Binding)]) {
        for (name, binding) in names {
            scopes[scopes.count - 1][name] = binding
        }
    }

    /// The bindings `pattern` makes: of a lone name, to a value of `type`; of each name in any other pattern, to a
    /// value of a type the code does not show.
    private func bindings(_ pattern: PatternSyntax, _ type: TypeEvidence) -> [(String, Binding)] {
        if let identifier = pattern.as(IdentifierPatternSyntax.self) {
            return [(identifier.identifier.name, .value(type))]
        }
        return pattern.boundNames.map { ($0, .value(.unknown)) }
    }

    /// The binding `name` resolves to where the walk is.
    private func binding(of name: String) -> Binding? {
        scopes[firstVisibleScope...].reversed().lazy.compactMap { $0[name] }.first
    }

    /// Resolves `name`, written as the function a call calls when `isCalled`.
    private func resolve(_ name: String, isCalled: Bool = false) {
        if let binding = binding(of: name) {
            resolve(binding, isCalled: isCalled)
        }
    }

    private func resolve(_ binding: Binding, isCalled: Bool) {
        switch binding {
        case .parameter(let parameter, _):
            usedParameters.insert(parameter)
        case .localFunctions(let functions) where isCalled:
            calls[enclosingLocalFunctions.last, default: []].formUnion(functions)
        case .localFunctions(let functions):
            values[enclosingLocalFunctions.last, default: []].formUnion(functions)
        case .configured(let bindings):
            for binding in bindings {
                resolve(binding, isCalled: isCalled)
            }
        case .declaration, .value:
            break
        }
    }

    // MARK: Types

    /// What the code shows of the type of `expression`, where the walk is.
    private func evidence(of expression: ExprSyntax) -> TypeEvidence {
        if let tuple = expression.as(TupleExprSyntax.self) {
            if tuple.elements.count == 1, let only = tuple.elements.first, only.label == nil {
                return evidence(of: only.expression)
            }
            return .tuple(
                tuple.elements.map { .init(label: $0.label?.name, type: evidence(of: $0.expression)) })
        }
        if let reference = expression.as(DeclReferenceExprSyntax.self), reference.argumentNames == nil,
            case .identifier = reference.baseName.tokenKind, !reference.isProjection
        {
            return evidence(ofName: reference.baseName.name, at: locations.position(of: reference.baseName))
        }
        if let access = expression.as(MemberAccessExprSyntax.self), let base = access.base,
            access.declName.argumentNames == nil, !access.declName.isProjection
        {
            return .member(access.memberName(on: evidence(of: base), locations))
        }
        if let call = expression.as(FunctionCallExprSyntax.self) {
            if let reference = call.calledExpression.as(DeclReferenceExprSyntax.self),
                case .identifier = reference.baseName.tokenKind, binding(of: reference.baseName.name)?.isValue != true
            {
                return .result(at: locations.position(of: reference.baseName))
            }
            if let access = call.calledExpression.as(MemberAccessExprSyntax.self), access.base != nil,
                !access.declName.isProjection
            {
                return .result(at: locations.memberPosition(access.declName))
            }
            return .unknown
        }
        if let chained = expression.as(OptionalChainingExprSyntax.self) {
            return .unwrapped(evidence(of: chained.expression))
        }
        if let forced = expression.as(ForceUnwrapExprSyntax.self) {
            return .unwrapped(evidence(of: forced.expression))
        }
        if let tried = expression.as(TryExprSyntax.self) {
            // `try?` flattens an optional result into its own optional.
            return tried.questionOrExclamationMark?.tokenKind == .postfixQuestionMark
                ? .unknown : evidence(of: tried.expression)
        }
        if let awaited = expression.as(AwaitExprSyntax.self) {
            return evidence(of: awaited.expression)
        }
        return .unknown
    }

    /// What the code shows of the type of the value `name`, written at `position`, refers to.
    private func evidence(ofName name: String, at position: Position) -> TypeEvidence {
        switch binding(of: name) {
        case .parameter(_, let type)?, .value(let type)?:
            type
        case .localFunctions?:
            .unknown
        case .configured?:
            .rebound
        case .declaration?, nil:
            .variable(at: position)
        }
    }

    // MARK: Statement lists

    override func visit(_ node: SourceFileSyntax) -> SyntaxVisitorContinueKind {
        walkStatements(node.statements)
        return .skipChildren
    }

    override func visit(_ node: CodeBlockSyntax) -> SyntaxVisitorContinueKind {
        walkStatements(node.statements)
        return .skipChildren
    }

    override func visit(_ node: AccessorBlockSyntax) -> SyntaxVisitorContinueKind {
        guard case .getter(let statements) = node.accessors else {
            return .visitChildren
        }
        walkStatements(statements)
        return .skipChildren
    }

    /// Walks statements in order: a local function or type is visible to all of them, a variable to those after it,
    /// and a `guard`'s bindings to those after the `guard`. Returns the names they bind.
    @discardableResult
    private func walkStatements(_ statements: CodeBlockItemListSyntax) -> [String: Binding] {
        var declared: [String: Binding] = [:]
        for statement in statements {
            guard case .decl(let declaration) = statement.item, let name = declaration.visibleThroughoutItsScope else {
                continue
            }
            if declaration.is(FunctionDeclSyntax.self), declaration.isInCode {
                localFunctions.insert(declaration.id)
                if case .localFunctions(let overloads) = declared[name] {
                    declared[name] = .localFunctions(overloads + [declaration.id])
                } else {
                    declared[name] = .localFunctions([declaration.id])
                }
            } else {
                declared[name] = .declaration
            }
        }
        return withScope(declared) {
            for statement in statements {
                switch statement.item {
                case .decl(let declaration):
                    if let variable = declaration.as(VariableDeclSyntax.self) {
                        walkVariable(variable)
                    } else if let block = declaration.as(IfConfigDeclSyntax.self) {
                        walkClauses(block)
                    } else {
                        walk(declaration)
                    }
                case .stmt(let statement):
                    if let guardStatement = statement.as(GuardStmtSyntax.self) {
                        walkGuard(guardStatement)
                    } else {
                        walk(statement)
                    }
                case .expr(let expression):
                    walk(expression)
                }
            }
        }
    }

    private func walkVariable(_ variable: VariableDeclSyntax) {
        walk(variable.attributes)
        for binding in variable.bindings {
            if let annotation = binding.typeAnnotation {
                walk(annotation)
            }
            let type =
                binding.typeAnnotation.map { $0.type.evidence(locations) }
                ?? binding.initializer.map { evidence(of: $0.value) } ?? .unknown
            if let initializer = binding.initializer {
                walk(initializer)
            }
            if let accessors = binding.accessorBlock {
                walk(accessors)
            }
            bind(bindings(binding.pattern, type))
        }
    }

    /// Walks each clause of an `#if` block among statements, and binds each name a clause binds to what it is after
    /// the block: that clause's binding under the configurations that compile it, and under the others the binding
    /// before the block.
    private func walkClauses(_ block: IfConfigDeclSyntax) {
        var bindings: [String: [Binding]] = [:]
        for clause in block.clauses {
            guard case .statements(let statements) = clause.elements else {
                walk(clause)
                continue
            }
            for (name, binding) in walkStatements(statements) {
                bindings[name, default: []].append(binding)
            }
        }
        bind(
            bindings.map { name, bindings in
                (name, .configured(bindings + (binding(of: name).map { [$0] } ?? [])))
            })
    }

    /// A clause's condition names compilation flags and platforms, never a value, so only its elements are walked.
    override func visit(_ node: IfConfigClauseSyntax) -> SyntaxVisitorContinueKind {
        if case .statements(let statements) = node.elements {
            walkStatements(statements)
        } else if let elements = node.elements {
            walk(elements)
        }
        return .skipChildren
    }

    private func walkGuard(_ guardStatement: GuardStmtSyntax) {
        var names: [(String, Binding)] = []
        withScope { names = walkConditions(guardStatement.conditions) }
        walk(guardStatement.body)
        bind(names)
    }

    /// Walks conditions in order, each seeing the names those before it bind, and returns what they bind.
    private func walkConditions(_ conditions: ConditionElementListSyntax) -> [(String, Binding)] {
        var names: [(String, Binding)] = []
        for element in conditions {
            let bound: [(String, Binding)]
            switch element.condition {
            case .expression(let expression):
                walk(expression)
                bound = []
            case .availability:
                bound = []
            case .matchingPattern(let condition):
                walk(condition.initializer)
                walk(condition.pattern)
                if let annotation = condition.typeAnnotation {
                    walk(annotation)
                }
                bound = bindings(condition.pattern, .unknown)
            case .optionalBinding(let condition):
                if let annotation = condition.typeAnnotation {
                    walk(annotation)
                }
                var type = TypeEvidence.unknown
                if let initializer = condition.initializer {
                    type = .unwrapped(evidence(of: initializer.value))
                    walk(initializer)
                } else if let name = condition.pattern.as(IdentifierPatternSyntax.self)?.identifier {
                    // `if let x` unwraps the `x` already visible.
                    type = .unwrapped(evidence(ofName: name.name, at: locations.position(of: name)))
                    resolve(name.name)
                }
                bound = bindings(condition.pattern, type)
            }
            bind(bound)
            names += bound
        }
        return names
    }

    // MARK: Statements that bind names

    override func visit(_ node: IfExprSyntax) -> SyntaxVisitorContinueKind {
        withScope {
            _ = walkConditions(node.conditions)
            walk(node.body)
        }
        if let elseBody = node.elseBody {
            walk(elseBody)
        }
        return .skipChildren
    }

    override func visit(_ node: WhileStmtSyntax) -> SyntaxVisitorContinueKind {
        withScope {
            _ = walkConditions(node.conditions)
            walk(node.body)
        }
        return .skipChildren
    }

    override func visit(_ node: ForStmtSyntax) -> SyntaxVisitorContinueKind {
        let element: TypeEvidence = node.awaitKeyword == nil ? .element(evidence(of: node.sequence)) : .unknown
        walk(node.sequence)
        if let annotation = node.typeAnnotation {
            walk(annotation)
        }
        withScope {
            walk(node.pattern)
            bind(bindings(node.pattern, element))
            if let whereClause = node.whereClause {
                walk(whereClause)
            }
            walk(node.body)
        }
        return .skipChildren
    }

    override func visit(_ node: SwitchCaseSyntax) -> SyntaxVisitorContinueKind {
        withScope {
            if case .case(let label) = node.label {
                for item in label.caseItems {
                    walk(item.pattern)
                    bind(bindings(item.pattern, .unknown))
                    if let whereClause = item.whereClause {
                        walk(whereClause)
                    }
                }
            }
            walkStatements(node.statements)
        }
        return .skipChildren
    }

    override func visit(_ node: CatchClauseSyntax) -> SyntaxVisitorContinueKind {
        withScope {
            if node.catchItems.isEmpty || node.catchItems.contains(where: { $0.pattern == nil }) {
                bind([("error", .value(.unknown))])
            }
            for item in node.catchItems {
                if let pattern = item.pattern {
                    walk(pattern)
                    bind(bindings(pattern, .unknown))
                }
                if let whereClause = item.whereClause {
                    walk(whereClause)
                }
            }
            walk(node.body)
        }
        return .skipChildren
    }

    override func visit(_ node: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
        var names: [String: Binding] = [:]
        if let signature = node.signature {
            for capture in signature.capture?.items ?? [] {
                guard let name = capture.name.boundName else {
                    continue
                }
                if let initializer = capture.initializer {
                    walk(initializer)
                } else {
                    // `[x]` captures the `x` already visible.
                    resolve(name)
                }
                names[name] = .value(.unknown)
            }
            switch signature.parameterClause {
            case .simpleInput(let parameters):
                for parameter in parameters {
                    parameter.name.boundName.map { names[$0] = .value(.unknown) }
                }
            case .parameterClause(let clause):
                for parameter in clause.parameters {
                    if let written = parameter.type {
                        walk(written)
                    }
                    let type = parameter.ellipsis == nil ? parameter.type?.evidence(locations) : nil
                    (parameter.secondName ?? parameter.firstName).boundName.map {
                        names[$0] = .value(type ?? .unknown)
                    }
                }
            case nil:
                break
            }
            if let effects = signature.effectSpecifiers {
                walk(effects)
            }
            if let result = signature.returnClause {
                walk(result)
            }
        }
        withScope(names) { walkStatements(node.statements) }
        return .skipChildren
    }

    // MARK: Declarations with parameters

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        walk(node.attributes)
        walkSignature(node.genericParameterClause, node.signature, where: node.genericWhereClause)
        if let body = node.body {
            let isLocal = localFunctions.contains(node.id)
            if isLocal {
                enclosingLocalFunctions.append(node.id)
            }
            withScope(names(of: node.signature.parameterClause, node.genericParameterClause)) { walk(body) }
            if isLocal {
                enclosingLocalFunctions.removeLast()
            }
        }
        return .skipChildren
    }

    override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
        walk(node.attributes)
        walkSignature(node.genericParameterClause, node.signature, where: node.genericWhereClause)
        if let body = node.body {
            withScope(names(of: node.signature.parameterClause, node.genericParameterClause)) { walk(body) }
        }
        return .skipChildren
    }

    override func visit(_ node: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind {
        walk(node.attributes)
        walkSignature(
            node.genericParameterClause, node.parameterClause, node.returnClause, where: node.genericWhereClause)
        if let accessors = node.accessorBlock {
            withScope(names(of: node.parameterClause, node.genericParameterClause)) { walk(accessors) }
        }
        return .skipChildren
    }

    override func visit(_ node: AccessorDeclSyntax) -> SyntaxVisitorContinueKind {
        var names: [String: Binding] = [:]
        if let parameter = node.parameters {
            parameter.name.boundName.map { names[$0] = .parameter(parameter.id, .unknown) }
        } else {
            switch node.accessorSpecifier.tokenKind {
            case .keyword(.set), .keyword(.willSet), .keyword(.`init`):
                names["newValue"] = .value(.unknown)
            case .keyword(.didSet):
                names["oldValue"] = .value(.unknown)
            default:
                break
            }
        }
        if let body = node.body {
            withScope(names) { walk(body) }
        }
        return .skipChildren
    }

    /// Walks a declaration's generic parameters, the parts of its signature and its `where` clause, where its generic
    /// parameters are visible.
    private func walkSignature(
        _ generics: GenericParameterClauseSyntax?, _ parts: any SyntaxProtocol...,
        where whereClause: GenericWhereClauseSyntax?
    ) {
        withScope(genericParameters(generics)) {
            if let generics {
                walk(generics)
            }
            for part in parts {
                walk(Syntax(part))
            }
            if let whereClause {
                walk(whereClause)
            }
        }
    }

    private func names(
        of clause: FunctionParameterClauseSyntax, _ generics: GenericParameterClauseSyntax?
    ) -> [String: Binding] {
        var names = genericParameters(generics)
        for parameter in clause.parameters {
            guard let name = (parameter.secondName ?? parameter.firstName).boundName else {
                continue
            }
            names[name] = .parameter(
                parameter.id, parameter.ellipsis == nil ? parameter.type.evidence(locations) : .unknown)
            if !parameter.attributes.isEmpty {
                // A property wrapper's projection and storage.
                names["$" + name] = .parameter(parameter.id, .unknown)
                names["_" + name] = .parameter(parameter.id, .unknown)
            }
        }
        return names
    }

    private func genericParameters(_ clause: GenericParameterClauseSyntax?) -> [String: Binding] {
        var names: [String: Binding] = [:]
        for parameter in clause?.parameters ?? [] {
            names[parameter.name.name] = .declaration
        }
        return names
    }

    // MARK: Type declarations, which see no enclosing scope, only their own generic parameters

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind { enterType(node) }
    override func visitPost(_ node: StructDeclSyntax) { leaveType() }
    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind { enterType(node) }
    override func visitPost(_ node: ClassDeclSyntax) { leaveType() }
    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind { enterType(node) }
    override func visitPost(_ node: EnumDeclSyntax) { leaveType() }
    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind { enterType(node) }
    override func visitPost(_ node: ActorDeclSyntax) { leaveType() }
    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind { enterType(node) }
    override func visitPost(_ node: ProtocolDeclSyntax) { leaveType() }
    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind { enterType(node) }
    override func visitPost(_ node: ExtensionDeclSyntax) { leaveType() }

    private func enterType(_ node: some DeclSyntaxProtocol) -> SyntaxVisitorContinueKind {
        enclosingFirstVisibleScopes.append(firstVisibleScope)
        firstVisibleScope = scopes.count
        scopes.append(genericParameters(node.asProtocol(WithGenericParametersSyntax.self)?.genericParameterClause))
        return .visitChildren
    }

    private func leaveType() {
        scopes.removeLast()
        firstVisibleScope = enclosingFirstVisibleScopes.removeLast()
    }

    // MARK: References

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        if let name = node.baseName.boundName {
            resolve(name, isCalled: node.parent?.as(FunctionCallExprSyntax.self)?.calledExpression.id == node.id)
            if case .identifier = node.baseName.tokenKind, binding(of: name)?.hidesMembers != true {
                unboundNames.insert(node.id)
            }
        }
        return .skipChildren
    }

    /// An attribute's name names no member.
    override func visit(_ node: IdentifierTypeSyntax) -> SyntaxVisitorContinueKind {
        if case .identifier = node.name.tokenKind, node.parent?.as(AttributeSyntax.self)?.attributeName.id != node.id,
            binding(of: node.name.name)?.hidesMembers != true
        {
            unboundNames.insert(node.id)
        }
        return .visitChildren
    }

    /// Only the base of `base.member` is an unqualified name.
    override func visit(_ node: MemberAccessExprSyntax) -> SyntaxVisitorContinueKind {
        memberBases[node.id] = node.base.map { evidence(of: $0) } ?? .unknown
        if let base = node.base {
            walk(base)
        }
        return .skipChildren
    }

    /// A component's base is the key path's root, written or not, or the component before it.
    override func visit(_ node: KeyPathExprSyntax) -> SyntaxVisitorContinueKind {
        var base = node.root.map { $0.evidence(locations) } ?? .unknown
        for component in node.components {
            switch component.component {
            case .property(let property):
                memberBases[property.id] = base
                base =
                    property.declName.isProjection
                    ? .unknown
                    : .member(
                        MemberName(
                            position: locations.memberPosition(property.declName),
                            name: property.declName.baseName.name, access: .keyPathComponent(base: base)))
            default:
                base = .unknown
            }
        }
        return .visitChildren
    }

    override func visit(_ node: KeyPathPropertyComponentSyntax) -> SyntaxVisitorContinueKind {
        .skipChildren
    }
}

extension PatternSyntax {
    fileprivate var boundNames: [String] {
        nameTokens.map(\.name)
    }
}

extension DeclReferenceExprSyntax {
    /// Whether it names a property wrapper's projection, `$name`, where the index records the wrapped property.
    fileprivate var isProjection: Bool {
        baseName.text.hasPrefix("$")
    }
}

extension DeclSyntax {
    /// The name of a local function or type, which Swift makes visible throughout the scope that declares it.
    fileprivate var visibleThroughoutItsScope: String? {
        asProtocol(NamedDeclSyntax.self)?.name.boundName
    }
}
