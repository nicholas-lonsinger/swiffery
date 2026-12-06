internal import SwiftSyntax

/// Resolves each unqualified name a tree's code refers to against the names visible where it is written, and keeps
/// the parameters some name resolves to.
///
/// A binding written inside an `#if` clause is visible only to the rest of that clause, so a name counts as a use
/// of a parameter when it refers to it under any configuration.
final class ParameterUsage: SyntaxVisitor {
    /// The `FunctionParameterSyntax` and `AccessorParametersSyntax` nodes some name refers to.
    private(set) var used: Set<SyntaxIdentifier> = []

    private enum Binding {
        case parameter(SyntaxIdentifier)
        case other
    }

    /// The names bound by each enclosing scope, innermost last.
    private var scopes: [[String: Binding]] = []
    /// The first scope visible from here: a type declaration sees none of the scopes around it.
    private var firstVisibleScope = 0
    private var enclosingFirstVisibleScopes: [Int] = []

    init(_ tree: SourceFileSyntax) {
        super.init(viewMode: .sourceAccurate)
        walk(tree)
    }

    // MARK: Scopes

    private func withScope(_ names: [String: Binding] = [:], _ body: () -> Void) {
        scopes.append(names)
        body()
        scopes.removeLast()
    }

    private func bind(_ names: [String]) {
        for name in names {
            scopes[scopes.count - 1][name] = .other
        }
    }

    private func resolve(_ name: String) {
        for scope in scopes[firstVisibleScope...].reversed() {
            if let binding = scope[name] {
                if case .parameter(let parameter) = binding {
                    used.insert(parameter)
                }
                return
            }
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
    /// and a `guard`'s bindings to those after the `guard`.
    private func walkStatements(_ statements: CodeBlockItemListSyntax) {
        var declared: [String: Binding] = [:]
        for statement in statements {
            if case .decl(let declaration) = statement.item, let name = declaration.visibleThroughoutItsScope {
                declared[name] = .other
            }
        }
        withScope(declared) {
            for statement in statements {
                switch statement.item {
                case .decl(let declaration):
                    if let variable = declaration.as(VariableDeclSyntax.self) {
                        walkVariable(variable)
                    } else if let conditional = declaration.as(IfConfigDeclSyntax.self) {
                        walkConditionalStatements(conditional)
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
            if let initializer = binding.initializer {
                walk(initializer)
            }
            if let accessors = binding.accessorBlock {
                walk(accessors)
            }
            bind(binding.pattern.boundNames)
        }
    }

    private func walkConditionalStatements(_ conditional: IfConfigDeclSyntax) {
        for clause in conditional.clauses {
            switch clause.elements {
            case .statements(let statements):
                walkStatements(statements)
            case let elements?:
                walk(elements)
            case nil:
                break
            }
        }
    }

    private func walkGuard(_ guardStatement: GuardStmtSyntax) {
        var names: [String] = []
        withScope { names = walkConditions(guardStatement.conditions) }
        walk(guardStatement.body)
        bind(names)
    }

    /// Walks conditions in order, each seeing the names those before it bind, and returns the names they bind.
    private func walkConditions(_ conditions: ConditionElementListSyntax) -> [String] {
        var names: [String] = []
        for element in conditions {
            let bound: [String]
            switch element.condition {
            case .expression(let expression):
                walk(expression)
                bound = []
            case .availability:
                bound = []
            case .matchingPattern(let condition):
                walk(condition.initializer)
                walk(condition.pattern)
                bound = condition.pattern.boundNames
            case .optionalBinding(let condition):
                bound = condition.pattern.boundNames
                if let initializer = condition.initializer {
                    walk(initializer)
                } else {
                    // `if let x` unwraps the `x` already visible.
                    bound.forEach(resolve)
                }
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
        walk(node.sequence)
        withScope {
            walk(node.pattern)
            bind(node.pattern.boundNames)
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
                    bind(item.pattern.boundNames)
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
            if node.catchItems.isEmpty {
                bind(["error"])
            }
            for item in node.catchItems {
                if let pattern = item.pattern {
                    walk(pattern)
                    bind(pattern.boundNames)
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
                names[name] = .other
            }
            switch signature.parameterClause {
            case .simpleInput(let parameters):
                for parameter in parameters {
                    parameter.name.boundName.map { names[$0] = .other }
                }
            case .parameterClause(let clause):
                for parameter in clause.parameters {
                    (parameter.secondName ?? parameter.firstName).boundName.map { names[$0] = .other }
                }
            case nil:
                break
            }
        }
        withScope(names) { walkStatements(node.statements) }
        return .skipChildren
    }

    // MARK: Declarations with parameters

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        walk(node.attributes)
        walk(node.signature)
        if let body = node.body {
            withScope(Self.names(of: node.signature.parameterClause)) { walk(body) }
        }
        return .skipChildren
    }

    override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
        walk(node.attributes)
        walk(node.signature)
        if let body = node.body {
            withScope(Self.names(of: node.signature.parameterClause)) { walk(body) }
        }
        return .skipChildren
    }

    override func visit(_ node: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind {
        walk(node.attributes)
        walk(node.parameterClause)
        if let accessors = node.accessorBlock {
            withScope(Self.names(of: node.parameterClause)) { walk(accessors) }
        }
        return .skipChildren
    }

    override func visit(_ node: AccessorDeclSyntax) -> SyntaxVisitorContinueKind {
        var names: [String: Binding] = [:]
        if let parameter = node.parameters {
            parameter.name.boundName.map { names[$0] = .parameter(parameter.id) }
        } else {
            switch node.accessorSpecifier.tokenKind {
            case .keyword(.set), .keyword(.willSet), .keyword(.`init`):
                names["newValue"] = .other
            case .keyword(.didSet):
                names["oldValue"] = .other
            default:
                break
            }
        }
        if let body = node.body {
            withScope(names) { walk(body) }
        }
        return .skipChildren
    }

    private static func names(of clause: FunctionParameterClauseSyntax) -> [String: Binding] {
        var names: [String: Binding] = [:]
        for parameter in clause.parameters {
            guard let name = (parameter.secondName ?? parameter.firstName).boundName else {
                continue
            }
            names[name] = .parameter(parameter.id)
            if !parameter.attributes.isEmpty {
                // A property wrapper's projection and storage.
                names["$" + name] = .parameter(parameter.id)
                names["_" + name] = .parameter(parameter.id)
            }
        }
        return names
    }

    // MARK: Type declarations, which see no enclosing scope

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind { enterType() }
    override func visitPost(_ node: StructDeclSyntax) { leaveType() }
    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind { enterType() }
    override func visitPost(_ node: ClassDeclSyntax) { leaveType() }
    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind { enterType() }
    override func visitPost(_ node: EnumDeclSyntax) { leaveType() }
    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind { enterType() }
    override func visitPost(_ node: ActorDeclSyntax) { leaveType() }
    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind { enterType() }
    override func visitPost(_ node: ProtocolDeclSyntax) { leaveType() }
    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind { enterType() }
    override func visitPost(_ node: ExtensionDeclSyntax) { leaveType() }

    private func enterType() -> SyntaxVisitorContinueKind {
        enclosingFirstVisibleScopes.append(firstVisibleScope)
        firstVisibleScope = scopes.count
        return .visitChildren
    }

    private func leaveType() {
        firstVisibleScope = enclosingFirstVisibleScopes.removeLast()
    }

    // MARK: References

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        node.baseName.boundName.map(resolve)
        return .skipChildren
    }

    /// Only the base of `base.member` is an unqualified name.
    override func visit(_ node: MemberAccessExprSyntax) -> SyntaxVisitorContinueKind {
        if let base = node.base {
            walk(base)
        }
        return .skipChildren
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

extension DeclSyntax {
    /// The name of a local function or type, which Swift makes visible throughout the scope that declares it.
    fileprivate var visibleThroughoutItsScope: String? {
        asProtocol(NamedDeclSyntax.self)?.name.boundName
    }
}
