internal import SwiftSyntax

/// Every `#if` clause of a tree, in source order, and where each is in `clauses`.
struct ClauseTable {
    let clauses: [Clause]
    private let indices: [SyntaxIdentifier: Int]

    init(_ tree: SourceFileSyntax, _ locations: Locations) {
        let finder = ClauseFinder(locations)
        finder.walk(tree)
        clauses = zip(finder.clauses, finder.names).map { clause, names in
            Clause(
                range: clause.range, parent: clause.parent, block: clause.block, condition: clause.condition,
                names: names, holdsOnlyImports: clause.holdsOnlyImports)
        }
        indices = finder.indices
    }

    /// The index of the innermost clause `node` is written in.
    func clause(enclosing node: some SyntaxProtocol) -> Int? {
        var ancestor = node.parent
        while let current = ancestor {
            if current.is(IfConfigClauseSyntax.self) {
                return indices[current.id]
            }
            ancestor = current.parent
        }
        return nil
    }

    private final class ClauseFinder: SyntaxVisitor {
        let locations: Locations
        private(set) var clauses:
            [(range: Range<Position>, parent: Int?, block: Int, condition: Condition?, holdsOnlyImports: Bool)] = []
        private(set) var names: [Set<String>] = []
        private(set) var indices: [SyntaxIdentifier: Int] = [:]
        private var enclosing: [Int] = []

        init(_ locations: Locations) {
            self.locations = locations
            super.init(viewMode: .sourceAccurate)
        }

        override func visit(_ node: IfConfigDeclSyntax) -> SyntaxVisitorContinueKind {
            let block = clauses.count
            for clause in node.clauses {
                indices[clause.id] = clauses.count
                clauses.append(
                    (
                        locations.range(of: clause), enclosing.last, block, clause.condition.map(Condition.init),
                        clause.holdsOnlyImports
                    ))
                names.append([])
                enclosing.append(clauses.count - 1)
                if let elements = clause.elements {
                    walk(elements)
                }
                enclosing.removeLast()
            }
            return .skipChildren
        }

        override func visit(_ token: TokenSyntax) -> SyntaxVisitorContinueKind {
            if let clause = enclosing.last, let name = token.referenceName {
                names[clause].insert(name)
            }
            return .visitChildren
        }
    }
}

extension TokenSyntax {
    /// The name by which the token may refer to a declaration: an identifier or operator that names no declaration,
    /// parameter or label where it is written; `init` and `Self` referred to; `subscript` for the `[` of a subscript
    /// call. `nil` for any other token.
    fileprivate var referenceName: String? {
        switch tokenKind {
        case .identifier:
            // `$name` reads the projection of the wrapped property `name`.
            guard !isDeclaredName, let name = identifier?.name else {
                return nil
            }
            return name.hasPrefix("$") ? String(name.dropFirst()) : name
        case .binaryOperator(let text), .prefixOperator(let text), .postfixOperator(let text):
            return isDeclaredName ? nil : text
        case .keyword(.`init`), .keyword(.Self):
            return parent?.is(DeclReferenceExprSyntax.self) == true || parent?.is(IdentifierTypeSyntax.self) == true
                ? text : nil
        case .leftSquare:
            return parent?.is(SubscriptCallExprSyntax.self) == true
                || parent?.is(KeyPathSubscriptComponentSyntax.self) == true ? "subscript" : nil
        default:
            return nil
        }
    }

    /// Whether the token is the name a declaration, a parameter or a label is written with, rather than a use of one.
    private var isDeclaredName: Bool {
        guard let keyPath = keyPathInParent else {
            return false
        }
        if keyPath == \IdentifierPatternSyntax.identifier {
            // A `var` or `let` declares the names of its pattern; a condition's or a loop's pattern may refer to one,
            // as `if let name` does.
            var node = parent?.parent
            while let current = node, current.is(TuplePatternSyntax.self) || current.is(TuplePatternElementSyntax.self)
                || current.is(TuplePatternElementListSyntax.self)
            {
                node = current.parent
            }
            return node?.is(PatternBindingSyntax.self) == true
        }
        return Self.declaredNameKeyPaths.contains { $0 == keyPath }
    }

    private static let declaredNameKeyPaths: [AnyKeyPath & Sendable] = [
        \FunctionDeclSyntax.name, \StructDeclSyntax.name, \ClassDeclSyntax.name, \EnumDeclSyntax.name,
        \ActorDeclSyntax.name, \ProtocolDeclSyntax.name, \TypeAliasDeclSyntax.name, \AssociatedTypeDeclSyntax.name,
        \MacroDeclSyntax.name, \OperatorDeclSyntax.name, \PrecedenceGroupDeclSyntax.name, \EnumCaseElementSyntax.name,
        \GenericParameterSyntax.name, \PrimaryAssociatedTypeSyntax.name, \FunctionParameterSyntax.firstName,
        \FunctionParameterSyntax.secondName, \EnumCaseParameterSyntax.firstName, \EnumCaseParameterSyntax.secondName,
        \ClosureParameterSyntax.firstName, \ClosureParameterSyntax.secondName, \ClosureShorthandParameterSyntax.name,
        \LabeledExprSyntax.label, \LabeledStmtSyntax.label, \TupleTypeElementSyntax.firstName,
        \TupleTypeElementSyntax.secondName, \MultipleTrailingClosureElementSyntax.label,
    ]
}

extension IfConfigClauseSyntax {
    fileprivate var holdsOnlyImports: Bool {
        switch elements {
        case nil:
            true
        case .statements(let items):
            items.allSatisfy { item in
                item.item.is(ImportDeclSyntax.self)
                    || item.item.as(IfConfigDeclSyntax.self)?.clauses.allSatisfy(\.holdsOnlyImports) == true
            }
        case .decls(let members):
            members.isEmpty
        case .switchCases, .postfixExpression, .attributes:
            false
        }
    }
}

extension Condition {
    init(_ expression: ExprSyntax) {
        self.init(text: expression.textWithoutComments, expression: Expression(expression))
    }
}

extension Condition.Expression {
    init(_ expression: ExprSyntax) {
        if let flag = expression.as(DeclReferenceExprSyntax.self), flag.argumentNames == nil {
            self = .flag(flag.baseName.text)
        } else if let literal = expression.as(BooleanLiteralExprSyntax.self) {
            self = .boolean(literal.literal.tokenKind == .keyword(.true))
        } else if let prefix = expression.as(PrefixOperatorExprSyntax.self), prefix.operator.text == "!" {
            self = .not(Self(prefix.expression))
        } else if let parenthesized = expression.as(TupleExprSyntax.self), parenthesized.elements.count == 1,
            let only = parenthesized.elements.first, only.label == nil
        {
            self = Self(only.expression)
        } else if let call = expression.as(FunctionCallExprSyntax.self),
            let function = call.calledExpression.as(DeclReferenceExprSyntax.self)
        {
            self = .call(
                function.baseName.text,
                arguments: call.arguments.map { $0.with(\.trailingComma, nil).textWithoutComments })
        } else if let sequence = expression.as(SequenceExprSyntax.self), let folded = Self(sequence) {
            self = folded
        } else {
            self = .unrecognized(expression.textWithoutComments)
        }
    }

    /// The operands of `||` and `&&` folded by their precedence, `&&` binding tighter; `nil` when another operator
    /// is among them.
    private init?(_ sequence: SequenceExprSyntax) {
        var disjuncts: [[Self]] = [[]]
        for (offset, element) in sequence.elements.enumerated() {
            if offset.isMultiple(of: 2) {
                disjuncts[disjuncts.count - 1].append(Self(element))
                continue
            }
            switch element.as(BinaryOperatorExprSyntax.self)?.operator.text {
            case "&&":
                break
            case "||":
                disjuncts.append([])
            default:
                return nil
            }
        }
        let conjunctions = disjuncts.map { $0.count == 1 ? $0[0] : .all($0) }
        self = conjunctions.count == 1 ? conjunctions[0] : .any(conjunctions)
    }
}

extension SyntaxProtocol {
    /// The node's text from its first token to its last less its comments, each removed with the space on one side
    /// of it.
    fileprivate var textWithoutComments: String {
        var text = ""
        var previous: TokenSyntax?
        for token in tokens(viewMode: .sourceAccurate) {
            if let previous {
                let gap = previous.trailingTrivia + token.leadingTrivia
                let pieces = gap.pieces
                if let first = pieces.firstIndex(where: \.isComment), let last = pieces.lastIndex(where: \.isComment) {
                    text += first > 0 && last < pieces.count - 1 ? " " : ""
                } else {
                    text += gap.description
                }
            }
            text += token.text
            previous = token
        }
        return text
    }
}
