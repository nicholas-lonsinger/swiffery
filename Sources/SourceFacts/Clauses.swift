internal import SwiftSyntax

/// Every `#if` clause of a tree, in source order, and where each is in `clauses`.
struct ClauseTable {
    private(set) var clauses: [Clause] = []
    private var indices: [SyntaxIdentifier: Int] = [:]

    init(_ tree: SourceFileSyntax, _ locations: Locations) {
        let finder = ClauseFinder(locations)
        finder.walk(tree)
        self = finder.table
    }

    private init() {}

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
        var table = ClauseTable()
        private var enclosing: [Int] = []

        init(_ locations: Locations) {
            self.locations = locations
            super.init(viewMode: .sourceAccurate)
        }

        override func visit(_ node: IfConfigDeclSyntax) -> SyntaxVisitorContinueKind {
            var earlier: [Condition] = []
            for clause in node.clauses {
                let condition = clause.condition.map(Condition.init)
                table.indices[clause.id] = table.clauses.count
                table.clauses.append(
                    Clause(
                        position: locations.position(of: clause.poundKeyword),
                        parent: enclosing.last,
                        condition: condition,
                        excluded: earlier))
                earlier += condition.map { [$0] } ?? []
                enclosing.append(table.clauses.count - 1)
                if let elements = clause.elements {
                    walk(elements)
                }
                enclosing.removeLast()
            }
            return .skipChildren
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
