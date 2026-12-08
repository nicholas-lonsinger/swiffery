internal import SwiftParser
internal import SwiftSyntax

/// Gathers a tree's declarations, imports and top-level statements.
final class Collector: SyntaxVisitor {
    private let locations: Locations
    private let clauses: ClauseTable
    private let usedParameters: Set<SyntaxIdentifier>
    private let localFunctionUses: [SyntaxIdentifier: Declaration.LocalFunctionUse]
    private let memberBases: [SyntaxIdentifier: TypeEvidence]
    private let unboundNames: Set<SyntaxIdentifier>

    /// In the order they were met; `finished()` sorts them.
    private var declarations: [Declaration] = []
    private(set) var imports: [Import] = []
    private(set) var hasTopLevelCode = false
    private(set) var sugaredTypeCalls: [SugaredTypeCall] = []
    private(set) var memberNames: [MemberName] = []
    private(set) var closures: [Range<Position>] = []
    private(set) var literals: [Literal] = []
    private(set) var impliedTypes: [ImpliedType] = []
    private var written: [SyntaxIdentifier: Written] = [:]

    private var enclosing: [Int] = []

    init(
        _ tree: SourceFileSyntax, _ locations: Locations, _ clauses: ClauseTable, usage: NameUsage
    ) {
        self.locations = locations
        self.clauses = clauses
        usedParameters = usage.usedParameters
        localFunctionUses = usage.localFunctionUses
        memberBases = usage.memberBases
        unboundNames = usage.unboundNames
        super.init(viewMode: .sourceAccurate)
        walk(tree)
    }

    /// The declarations sorted by where their ranges start, and the syntax that writes each declaration or import.
    func finished() -> (declarations: [Declaration], written: [SyntaxIdentifier: Written]) {
        let order = declarations.indices.sorted {
            (declarations[$0].range.lowerBound, $0) < (declarations[$1].range.lowerBound, $1)
        }
        var renumbered = [Int](repeating: 0, count: order.count)
        for (new, old) in order.enumerated() {
            renumbered[old] = new
        }
        let sorted = order.map { old in
            var declaration = declarations[old]
            declaration.parent = declaration.parent.map { renumbered[$0] }
            return declaration
        }
        return (sorted, written.mapValues { $0.renumbered(renumbered) })
    }

    // MARK: Declarations

    private func add(
        _ kind: Declaration.Kind, _ name: String, at namePosition: AbsolutePosition, range: Range<Position>,
        writtenIn node: some SyntaxProtocol, attributes: AttributeListSyntax?, modifiers: [Modifier] = [],
        inheritance: InheritanceClauseSyntax? = nil, implementation: [Range<Position>]? = nil,
        untypedInitialValue: Range<Position>? = nil, missingInitialValue: Declaration.MissingInitialValue? = nil,
        writtenType: TypeSyntax? = nil, body: Body = .none, delegates: Bool = false, parameters: [Parameter] = []
    ) -> Int {
        let scope: Declaration.Scope =
            if let use = localFunctionUses[node.id] {
                .localFunction(use)
            } else {
                node.isInCode ? .inCode : .outsideCode
            }
        let resultType = node.as(FunctionDeclSyntax.self)?.signature.returnClause?.type
            ?? node.as(SubscriptDeclSyntax.self)?.returnClause.type
        let type =
            writtenType ?? resultType ?? node.as(TypeAliasDeclSyntax.self)?.initializer.value
            ?? node.as(AssociatedTypeDeclSyntax.self)?.initializer?.value
        declarations.append(
            Declaration(
                kind: kind,
                name: name,
                namePosition: locations.position(namePosition),
                range: range,
                parent: enclosing.last,
                clause: clauses.clause(enclosing: node),
                scope: scope,
                attributes: attributes.map(self.attributes) ?? [],
                modifiers: modifiers,
                inheritance: inheritance?.inheritedTypes.map {
                    InheritedType(
                        name: $0.type.trimmedDescription, position: locations.position($0.type.namePosition),
                        range: locations.range(of: $0.type))
                } ?? [],
                implementation: implementation ?? implementationRanges(of: node),
                untypedInitialValue: untypedInitialValue,
                missingInitialValue: missingInitialValue,
                genericParameters: node.asProtocol(WithGenericParametersSyntax.self)?.genericParameterClause?
                    .parameters.map(\.name.name) ?? [],
                type: type?.evidence(locations) ?? .unknown,
                typeRange: type.map(locations.range(of:)),
                typeNames: type?.names ?? [],
                body: body,
                delegates: delegates,
                parameters: parameters))
        return declarations.count - 1
    }

    /// The code a declaration other than a variable writes for itself rather than for its interface.
    private func implementationRanges(of node: some SyntaxProtocol) -> [Range<Position>] {
        let syntax = Syntax(node)
        let block: (any SyntaxProtocol)? =
            if let group = syntax.asProtocol(DeclGroupSyntax.self) {
                group.memberBlock
            } else if let function = syntax.as(FunctionDeclSyntax.self) {
                function.body
            } else if let initializer = syntax.as(InitializerDeclSyntax.self) {
                initializer.body
            } else if let deinitializer = syntax.as(DeinitializerDeclSyntax.self) {
                deinitializer.body
            } else if let subscriptDecl = syntax.as(SubscriptDeclSyntax.self) {
                subscriptDecl.accessorBlock
            } else if let accessor = syntax.as(AccessorDeclSyntax.self) {
                accessor.body
            } else if syntax.is(AccessorBlockSyntax.self) {
                syntax
            } else {
                nil
            }
        return block.map { [locations.range(of: $0)] } ?? []
    }

    private func modifier(_ modifier: DeclModifierSyntax) -> Modifier {
        Modifier(
            name: modifier.name.text, detail: modifier.detail?.detail.text,
            position: locations.position(of: modifier.name))
    }

    /// Adds a declaration that one node writes, and visits the node's children inside it.
    private func open(
        _ kind: Declaration.Kind, _ node: some SyntaxProtocol, name: String, at nameToken: TokenSyntax,
        attributes: AttributeListSyntax?, modifiers: DeclModifierListSyntax,
        inheritance: InheritanceClauseSyntax? = nil,
        body: Body = .none, delegates: Bool = false, parameters: [Parameter] = []
    ) -> SyntaxVisitorContinueKind {
        open(
            kind, node, name: name, at: nameToken.positionAfterSkippingLeadingTrivia, attributes: attributes,
            modifiers: modifiers.map(modifier), inheritance: inheritance, body: body, delegates: delegates,
            parameters: parameters)
    }

    private func open(
        _ kind: Declaration.Kind, _ node: some SyntaxProtocol, name: String, at namePosition: AbsolutePosition,
        attributes: AttributeListSyntax?, modifiers: [Modifier], inheritance: InheritanceClauseSyntax? = nil,
        body: Body = .none, delegates: Bool = false, parameters: [Parameter] = []
    ) -> SyntaxVisitorContinueKind {
        let index = add(
            kind, name, at: namePosition, range: locations.range(of: node), writtenIn: node, attributes: attributes,
            modifiers: modifiers, inheritance: inheritance, body: body, delegates: delegates, parameters: parameters)
        written[node.id] = Written(.declarations([index]), node, nameAt: namePosition)
        enclosing.append(index)
        return .visitChildren
    }

    private func close() {
        enclosing.removeLast()
    }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        open(
            .class, node, name: node.name.name, at: node.name, attributes: node.attributes, modifiers: node.modifiers,
            inheritance: node.inheritanceClause)
    }

    override func visitPost(_ node: ClassDeclSyntax) { close() }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        open(
            .struct, node, name: node.name.name, at: node.name, attributes: node.attributes, modifiers: node.modifiers,
            inheritance: node.inheritanceClause)
    }

    override func visitPost(_ node: StructDeclSyntax) { close() }

    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
        open(
            .enum, node, name: node.name.name, at: node.name, attributes: node.attributes, modifiers: node.modifiers,
            inheritance: node.inheritanceClause)
    }

    override func visitPost(_ node: EnumDeclSyntax) { close() }

    override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
        open(
            .actor, node, name: node.name.name, at: node.name, attributes: node.attributes, modifiers: node.modifiers,
            inheritance: node.inheritanceClause)
    }

    override func visitPost(_ node: ActorDeclSyntax) { close() }

    override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
        open(
            .protocol, node, name: node.name.name, at: node.name, attributes: node.attributes,
            modifiers: node.modifiers, inheritance: node.inheritanceClause)
    }

    override func visitPost(_ node: ProtocolDeclSyntax) { close() }

    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        open(
            .extension, node, name: node.extendedType.trimmedDescription, at: node.extendedType.namePosition,
            attributes: node.attributes, modifiers: node.modifiers.map(modifier), inheritance: node.inheritanceClause)
    }

    override func visitPost(_ node: ExtensionDeclSyntax) { close() }

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        let body = Body(node.body)
        return open(
            .function, node, name: node.name.name, at: node.name, attributes: node.attributes,
            modifiers: node.modifiers, body: body,
            parameters: parameters(node.signature.parameterClause, labeled: !node.name.isOperator, body: body))
    }

    override func visitPost(_ node: FunctionDeclSyntax) { close() }

    override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
        let body = Body(node.body)
        return open(
            .initializer, node, name: node.initKeyword.text, at: node.initKeyword, attributes: node.attributes,
            modifiers: node.modifiers, body: body, delegates: node.body.map(DelegationFinder.delegates) ?? false,
            parameters: parameters(node.signature.parameterClause, labeled: true, body: body))
    }

    override func visitPost(_ node: InitializerDeclSyntax) { close() }

    override func visit(_ node: DeinitializerDeclSyntax) -> SyntaxVisitorContinueKind {
        open(
            .deinitializer, node, name: node.deinitKeyword.text, at: node.deinitKeyword, attributes: node.attributes,
            modifiers: node.modifiers, body: Body(node.body))
    }

    override func visitPost(_ node: DeinitializerDeclSyntax) { close() }

    override func visit(_ node: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind {
        let body = Body(node.accessorBlock)
        return open(
            .subscript, node, name: node.subscriptKeyword.text, at: node.subscriptKeyword,
            attributes: node.attributes, modifiers: node.modifiers, body: body,
            parameters: parameters(node.parameterClause, labeled: false, body: body))
    }

    override func visitPost(_ node: SubscriptDeclSyntax) { close() }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        open(
            .typealias, node, name: node.name.name, at: node.name, attributes: node.attributes,
            modifiers: node.modifiers)
    }

    override func visitPost(_ node: TypeAliasDeclSyntax) { close() }

    override func visit(_ node: AssociatedTypeDeclSyntax) -> SyntaxVisitorContinueKind {
        open(
            .associatedType, node, name: node.name.name, at: node.name, attributes: node.attributes,
            modifiers: node.modifiers, inheritance: node.inheritanceClause)
    }

    override func visitPost(_ node: AssociatedTypeDeclSyntax) { close() }

    override func visit(_ node: OperatorDeclSyntax) -> SyntaxVisitorContinueKind {
        open(
            .operator, node, name: node.name.text, at: node.name.positionAfterSkippingLeadingTrivia, attributes: nil,
            modifiers: [
                Modifier(
                    name: node.fixitySpecifier.text, detail: nil,
                    position: locations.position(of: node.fixitySpecifier))
            ])
    }

    override func visitPost(_ node: OperatorDeclSyntax) { close() }

    override func visit(_ node: PrecedenceGroupDeclSyntax) -> SyntaxVisitorContinueKind {
        open(
            .precedenceGroup, node, name: node.name.name, at: node.name, attributes: node.attributes,
            modifiers: node.modifiers)
    }

    override func visitPost(_ node: PrecedenceGroupDeclSyntax) { close() }

    override func visit(_ node: MacroDeclSyntax) -> SyntaxVisitorContinueKind {
        open(
            .macro, node, name: node.name.name, at: node.name, attributes: node.attributes, modifiers: node.modifiers,
            parameters: parameters(node.signature.parameterClause, labeled: true, body: .none))
    }

    override func visitPost(_ node: MacroDeclSyntax) { close() }

    override func visit(_ node: AccessorDeclSyntax) -> SyntaxVisitorContinueKind {
        let body = Body(node.body)
        let parameters = node.parameters.map { parameter in
            [
                Parameter(
                    label: nil,
                    name: parameter.name.boundName,
                    position: locations.position(of: parameter.name),
                    isUsed: usage(of: parameter, named: parameter.name.boundName, body: body),
                    type: nil,
                    typeNames: [],
                    specifiers: [],
                    isWrapped: false,
                    isVariadic: false,
                    defaultValue: nil)
            ]
        }
        return open(
            .accessor, node, name: node.accessorSpecifier.text, at: node.accessorSpecifier,
            attributes: node.attributes, modifiers: node.modifiers, body: body, parameters: parameters ?? [])
    }

    override func visitPost(_ node: AccessorDeclSyntax) { close() }

    /// A getter written as bare braces is a declaration of its own.
    override func visit(_ node: AccessorBlockSyntax) -> SyntaxVisitorContinueKind {
        guard case .getter(let statements) = node.accessors else {
            return .visitChildren
        }
        return open(
            .accessor, node, name: "get", at: node.leftBrace.positionAfterSkippingLeadingTrivia, attributes: nil,
            modifiers: [], body: Body(statements))
    }

    override func visitPost(_ node: AccessorBlockSyntax) {
        if case .getter = node.accessors {
            close()
        }
    }

    /// Each name a `var` or `let` binds is a declaration; the first of a binding holds what the binding writes.
    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        let modifiers = node.modifiers.map(modifier)
        var indices: [Int] = []
        for (offset, binding) in node.bindings.enumerated() {
            let start =
                offset == 0 ? node.positionAfterSkippingLeadingTrivia : binding.positionAfterSkippingLeadingTrivia
            let whole = locations.position(start)..<locations.position(binding.endBeforeTrailingComma)
            let body = Body(binding.accessorBlock)
            let value = binding.initializer.map { locations.range(of: $0.value) }
            let typedValue = binding.typeAnnotation == nil ? nil : value
            let implementation = [binding.accessorBlock.map(locations.range(of:)), typedValue].compactMap(\.self)
            let missing = missingInitialValue(of: binding, in: node)
            var first: Int?
            for name in binding.pattern.nameTokens {
                let index = add(
                    .variable, name.name, at: name.positionAfterSkippingLeadingTrivia,
                    range: first == nil ? whole : locations.range(of: name), writtenIn: node,
                    attributes: node.attributes, modifiers: modifiers,
                    implementation: first == nil ? implementation : [],
                    untypedInitialValue: first == nil && binding.typeAnnotation == nil ? value : nil,
                    missingInitialValue: missing,
                    writtenType: binding.pattern.is(IdentifierPatternSyntax.self) ? binding.typeAnnotation?.type : nil,
                    body: body)
                first = first ?? index
                indices.append(index)
            }
            within(first) {
                if offset == 0 {
                    walk(node.attributes)
                }
                walk(binding)
            }
        }
        if let nameToken = node.bindings.lazy.flatMap(\.pattern.nameTokens).first {
            written[node.id] = Written(
                .declarations(indices), node, nameAt: nameToken.positionAfterSkippingLeadingTrivia)
        }
        return .skipChildren
    }

    /// What the names a binding declares hold before an initializer gives them a value, when they store one the
    /// binding writes none for: a binding with no accessor, or only `willSet` and `didSet`, stores its value.
    private func missingInitialValue(
        of binding: PatternBindingSyntax, in node: VariableDeclSyntax
    ) -> Declaration.MissingInitialValue? {
        let isStored =
            switch binding.accessorBlock?.accessors {
            case nil: true
            case .getter: false
            case .accessors(let accessors):
                accessors.allSatisfy { accessor in
                    [.keyword(.willSet), .keyword(.didSet)].contains(accessor.accessorSpecifier.tokenKind)
                }
            }
        guard isStored, binding.initializer == nil else {
            return nil
        }
        let type = binding.typeAnnotation?.type
        let isOptional =
            type?.is(OptionalTypeSyntax.self) == true || type?.is(ImplicitlyUnwrappedOptionalTypeSyntax.self) == true
        let startsAsNil =
            node.attributes.isEmpty && node.bindingSpecifier.tokenKind == .keyword(.var)
            && binding.pattern.is(IdentifierPatternSyntax.self) && isOptional
        return startsAsNil ? .startsAsNil : .unset
    }

    /// Each element of a `case` is a declaration; the first holds what the elements share.
    override func visit(_ node: EnumCaseDeclSyntax) -> SyntaxVisitorContinueKind {
        let modifiers = node.modifiers.map(modifier)
        var indices: [Int] = []
        for (offset, element) in node.elements.enumerated() {
            let start =
                offset == 0 ? node.positionAfterSkippingLeadingTrivia : element.positionAfterSkippingLeadingTrivia
            let index = add(
                .enumCase, element.name.name, at: element.name.positionAfterSkippingLeadingTrivia,
                range: locations.position(start)..<locations.position(element.endBeforeTrailingComma),
                writtenIn: node, attributes: node.attributes, modifiers: modifiers,
                parameters: element.parameterClause.map(parameters) ?? [])
            within(index) {
                if offset == 0 {
                    walk(node.attributes)
                }
                walk(element)
            }
            indices.append(index)
        }
        if let first = node.elements.first {
            written[node.id] = Written(
                .declarations(indices), node, nameAt: first.name.positionAfterSkippingLeadingTrivia)
        }
        return .skipChildren
    }

    private func within(_ index: Int?, _ body: () -> Void) {
        guard let index else {
            body()
            return
        }
        enclosing.append(index)
        body()
        enclosing.removeLast()
    }

    /// A declaration in an `@abi` attribute names another's ABI, and is not one of the file's declarations.
    override func visit(_ node: ABIAttributeArgumentsSyntax) -> SyntaxVisitorContinueKind {
        .skipChildren
    }

    // MARK: Parts of declarations

    private func attributes(_ list: AttributeListSyntax) -> [Attribute] {
        list.flatMap { element -> [Attribute] in
            switch element {
            case .attribute(let attribute):
                return [
                    Attribute(
                        name: attribute.attributeName.trimmedDescription,
                        position: locations.position(attribute.attributeName.namePosition),
                        range: locations.range(of: attribute),
                        arguments: attribute.arguments?.trimmedDescription,
                        clause: clauses.clause(enclosing: attribute))
                ]
            case .ifConfigDecl(let conditional):
                return conditional.clauses.flatMap { clause -> [Attribute] in
                    guard case .attributes(let inner) = clause.elements else {
                        return []
                    }
                    return attributes(inner)
                }
            }
        }
    }

    private func parameters(_ clause: FunctionParameterClauseSyntax, labeled: Bool, body: Body) -> [Parameter] {
        clause.parameters.map { parameter in
            let nameToken = parameter.secondName ?? parameter.firstName
            return Parameter(
                // A subscript's or operator's lone name is not a label.
                label: labeled || parameter.secondName != nil ? parameter.firstName.boundName : nil,
                name: nameToken.boundName,
                position: locations.position(of: nameToken),
                isUsed: usage(of: parameter, named: nameToken.boundName, body: body),
                type: parameter.type.withoutSpecifiers.trimmedDescription,
                typeNames: parameter.type.names,
                specifiers: parameter.type.specifiers,
                isWrapped: !parameter.attributes.isEmpty,
                isVariadic: parameter.ellipsis != nil
                    || parameter.type.withoutSpecifiers.is(PackExpansionTypeSyntax.self),
                defaultValue: parameter.defaultValue.map { locations.range(of: $0.value) })
        }
    }

    private func parameters(_ clause: EnumCaseParameterClauseSyntax) -> [Parameter] {
        clause.parameters.map { parameter in
            let nameToken = parameter.secondName ?? parameter.firstName
            return Parameter(
                label: parameter.firstName?.boundName,
                name: nameToken?.boundName,
                position: locations.position(
                    nameToken?.positionAfterSkippingLeadingTrivia
                        ?? parameter.type.positionAfterSkippingLeadingTrivia),
                isUsed: nil,
                type: parameter.type.withoutSpecifiers.trimmedDescription,
                typeNames: parameter.type.names,
                specifiers: parameter.type.specifiers,
                isWrapped: false,
                isVariadic: false,
                defaultValue: parameter.defaultValue.map { locations.range(of: $0.value) })
        }
    }

    private func usage(of parameter: some SyntaxProtocol, named name: String?, body: Body) -> Bool? {
        name == nil || body == .none ? nil : usedParameters.contains(parameter.id)
    }

    // MARK: Code

    override func visit(_ node: CodeBlockItemSyntax) -> SyntaxVisitorContinueKind {
        // At file scope a freestanding macro, as `#Preview` or `#warning` is, parses as an expression.
        if !node.item.is(DeclSyntax.self), !node.item.is(MacroExpansionExprSyntax.self), !node.isInCode {
            hasTopLevelCode = true
        }
        return .visitChildren
    }

    override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
        let callee = node.calledExpression
        if let access = callee.as(MemberAccessExprSyntax.self),
            access.declName.baseName.tokenKind == .keyword(.`init`)
        {
            if let type = access.base?.unparenthesized, let (sugar, wrapped) = type.sugar {
                addSugaredTypeCall(type, sugar, wrapped, arguments: nil)
            }
        } else if let (sugar, wrapped) = callee.unparenthesized.sugar {
            let arguments =
                node.arguments.map { SugaredTypeCall.Argument.labeled($0.label?.name) }
                + (node.trailingClosure == nil ? [] : [.trailingClosure])
                + node.additionalTrailingClosures.map { .labeled($0.label.boundName) }
            addSugaredTypeCall(callee.unparenthesized, sugar, wrapped, arguments: arguments)
        }
        return .visitChildren
    }

    override func visit(_ node: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
        closures.append(locations.range(of: node))
        return .visitChildren
    }

    private func addSugaredTypeCall(
        _ type: ExprSyntax, _ sugar: SugaredTypeCall.Sugar, _ wrapped: ExprSyntax,
        arguments: [SugaredTypeCall.Argument]?
    ) {
        sugaredTypeCalls.append(
            SugaredTypeCall(
                position: locations.position(type.positionAfterSkippingLeadingTrivia), sugar: sugar,
                wrappedType: wrapped.typeNamePosition.map { locations.position($0) }, arguments: arguments))
    }

    // MARK: Literals

    override func visit(_ node: IntegerLiteralExprSyntax) -> SyntaxVisitorContinueKind {
        addLiteral(.integer, node)
    }

    override func visit(_ node: FloatLiteralExprSyntax) -> SyntaxVisitorContinueKind {
        addLiteral(.float, node)
    }

    override func visit(_ node: BooleanLiteralExprSyntax) -> SyntaxVisitorContinueKind {
        addLiteral(.boolean, node)
    }

    override func visit(_ node: StringLiteralExprSyntax) -> SyntaxVisitorContinueKind {
        addLiteral(node.representedLiteralValue?.count == 1 ? .character : .string, node)
    }

    override func visit(_ node: MacroExpansionExprSyntax) -> SyntaxVisitorContinueKind {
        if let kind = Self.objectLiterals[node.macroName.text] {
            return addLiteral(kind, node)
        }
        return addImpliedType(Self.builtInMacros.contains(node.macroName.text) ? .standard : .macroExpansion, node)
    }

    private static let objectLiterals: [String: Literal.Kind] = [
        "colorLiteral": .color, "imageLiteral": .image, "fileLiteral": .fileReference,
    ]

    /// The expression macros the compiler expands itself, each to a value of a type of the standard library's or of a
    /// platform's module.
    private static let builtInMacros: Set<String> = [
        "column", "dsohandle", "file", "fileID", "filePath", "function", "isolation", "keyPath", "line", "selector",
    ]

    private func addLiteral(_ kind: Literal.Kind, _ node: some SyntaxProtocol) -> SyntaxVisitorContinueKind {
        if !node.isInCondition {
            literals.append(Literal(kind: kind, position: locations.position(node.positionAfterSkippingLeadingTrivia)))
        }
        return .visitChildren
    }

    // MARK: Implied types

    override func visit(_ node: ArrayTypeSyntax) -> SyntaxVisitorContinueKind {
        addImpliedType(.array, node)
    }

    override func visit(_ node: ArrayExprSyntax) -> SyntaxVisitorContinueKind {
        addImpliedType(.array, node)
    }

    override func visit(_ node: DictionaryTypeSyntax) -> SyntaxVisitorContinueKind {
        addImpliedType(.dictionary, node)
    }

    override func visit(_ node: DictionaryExprSyntax) -> SyntaxVisitorContinueKind {
        addImpliedType(.dictionary, node)
    }

    override func visit(_ node: OptionalTypeSyntax) -> SyntaxVisitorContinueKind {
        addImpliedType(.optional, node)
    }

    override func visit(_ node: ImplicitlyUnwrappedOptionalTypeSyntax) -> SyntaxVisitorContinueKind {
        addImpliedType(.optional, node)
    }

    override func visit(_ node: NilLiteralExprSyntax) -> SyntaxVisitorContinueKind {
        addImpliedType(.optional, node)
    }

    override func visit(_ node: OptionalChainingExprSyntax) -> SyntaxVisitorContinueKind {
        addImpliedType(.optional, node)
    }

    override func visit(_ node: TryExprSyntax) -> SyntaxVisitorContinueKind {
        node.questionOrExclamationMark?.tokenKind == .postfixQuestionMark
            ? addImpliedType(.optional, node) : .visitChildren
    }

    override func visit(_ node: AsExprSyntax) -> SyntaxVisitorContinueKind {
        node.questionOrExclamationMark?.tokenKind == .postfixQuestionMark
            ? addImpliedType(.optional, node) : .visitChildren
    }

    override func visit(_ node: InlineArrayTypeSyntax) -> SyntaxVisitorContinueKind {
        addImpliedType(.standard, node)
    }

    override func visit(_ node: KeyPathExprSyntax) -> SyntaxVisitorContinueKind {
        addImpliedType(.standard, node)
    }

    override func visit(_ node: RegexLiteralExprSyntax) -> SyntaxVisitorContinueKind {
        addImpliedType(.standard, node)
    }

    private func addImpliedType(_ kind: ImpliedType.Kind, _ node: some SyntaxProtocol) -> SyntaxVisitorContinueKind {
        if !node.isInCondition {
            impliedTypes.append(
                ImpliedType(kind: kind, position: locations.position(node.positionAfterSkippingLeadingTrivia)))
        }
        return .visitChildren
    }

    // MARK: Members

    override func visit(_ node: MemberAccessExprSyntax) -> SyntaxVisitorContinueKind {
        if node.declName.namesMember {
            memberNames.append(node.memberName(on: memberBases[node.id] ?? .unknown, locations))
        }
        return .visitChildren
    }

    override func visit(_ node: KeyPathPropertyComponentSyntax) -> SyntaxVisitorContinueKind {
        if node.declName.namesMember {
            memberNames.append(
                MemberName(
                    position: locations.memberPosition(node.declName), name: node.declName.baseName.name,
                    access: .keyPathComponent(base: memberBases[node.id] ?? .unknown)))
        }
        return .visitChildren
    }

    override func visit(_ node: MemberTypeSyntax) -> SyntaxVisitorContinueKind {
        memberNames.append(
            MemberName(
                position: locations.position(of: node.name), name: node.name.name,
                access: .dot(locations.position(of: node.period), base: node.baseType.evidence(locations))))
        return .visitChildren
    }

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        if unboundNames.contains(node.id) {
            addUnqualifiedMemberName(node.baseName.name, at: locations.memberPosition(node))
        }
        return .visitChildren
    }

    override func visit(_ node: IdentifierTypeSyntax) -> SyntaxVisitorContinueKind {
        if unboundNames.contains(node.id) {
            addUnqualifiedMemberName(node.name.name, at: locations.position(of: node.name))
        }
        return .visitChildren
    }

    /// Adds a name written unqualified where it may name a member of a type it is written in.
    private func addUnqualifiedMemberName(_ name: String, at position: Position) {
        let types = enclosing.reversed().filter { declarations[$0].kind.declaresMembers }
        if !types.isEmpty {
            memberNames.append(
                MemberName(
                    position: position, name: name,
                    access: .unqualified(in: types.map { declarations[$0].namePosition })))
        }
    }

    // MARK: Imports

    override func visit(_ node: ImportDeclSyntax) -> SyntaxVisitorContinueKind {
        written[node.id] = Written(.import(imports.count), node, nameAt: node.path.positionAfterSkippingLeadingTrivia)
        imports.append(
            Import(
                path: node.path.map(\.name.name),
                kind: node.importKindSpecifier?.text,
                position: locations.position(node.path.positionAfterSkippingLeadingTrivia),
                range: locations.range(of: node),
                attributes: attributes(node.attributes),
                modifiers: node.modifiers.map(modifier),
                clause: clauses.clause(enclosing: node)))
        return .skipChildren
    }
}

/// What a declaration's or import's syntax writes, the stretch from its first token to its name, and where its last
/// token ends.
struct Written {
    let target: Target
    let header: ClosedRange<AbsolutePosition>
    let end: AbsolutePosition

    enum Target {
        case declarations([Int])
        case `import`(Int)
    }

    init(_ target: Target, _ node: some SyntaxProtocol, nameAt name: AbsolutePosition) {
        self.init(
            target: target, header: node.positionAfterSkippingLeadingTrivia...name,
            end: node.endPositionBeforeTrailingTrivia)
    }

    private init(target: Target, header: ClosedRange<AbsolutePosition>, end: AbsolutePosition) {
        self.target = target
        self.header = header
        self.end = end
    }

    func renumbered(_ renumbered: [Int]) -> Written {
        guard case .declarations(let indices) = target else {
            return self
        }
        return Written(target: .declarations(indices.map { renumbered[$0] }), header: header, end: end)
    }
}

extension Body {
    init(_ block: CodeBlockSyntax?) {
        self = block.map { Body($0.statements) } ?? .none
    }

    init(_ statements: CodeBlockItemListSyntax) {
        if statements.count == 1, let call = statements.first?.item.as(FunctionCallExprSyntax.self) {
            self = .onlyCall(call.calledExpression.trimmedDescription)
        } else {
            self = .code
        }
    }

    /// The accessors' bodies taken together.
    init(_ block: AccessorBlockSyntax?) {
        switch block?.accessors {
        case .getter(let statements):
            self.init(statements)
        case .accessors(let accessors):
            let bodies = accessors.compactMap { $0.body.map { Body($0.statements) } }
            guard let first = bodies.first else {
                self = .none
                return
            }
            self = bodies.allSatisfy { $0 == first } ? first : .code
        case nil:
            self = .none
        }
    }
}

/// Finds a call of `super.init` or `self.init` in an initializer's body, outside the declarations written in it.
private final class DelegationFinder: SyntaxAnyVisitor {
    private var found = false

    static func delegates(_ body: CodeBlockSyntax) -> Bool {
        let finder = DelegationFinder(viewMode: .sourceAccurate)
        finder.walk(body)
        return finder.found
    }

    override func visitAny(_ node: Syntax) -> SyntaxVisitorContinueKind {
        if found || node.is(DeclSyntax.self) {
            return .skipChildren
        }
        if let access = node.as(MemberAccessExprSyntax.self), access.declName.baseName.tokenKind == .keyword(.`init`),
            let base = access.base,
            base.is(SuperExprSyntax.self)
                || base.as(DeclReferenceExprSyntax.self)?.baseName.tokenKind == .keyword(.self)
        {
            found = true
        }
        return .visitChildren
    }
}

extension DeclReferenceExprSyntax {
    /// Whether, named after a `.` or in a key path's component, it names a member: `self` and a tuple element's index
    /// name none.
    fileprivate var namesMember: Bool {
        switch baseName.tokenKind {
        case .keyword(.self), .integerLiteral: false
        default: true
        }
    }
}

extension Declaration.Kind {
    /// Whether it declares or extends a type, whose members code in its body names unqualified.
    fileprivate var declaresMembers: Bool {
        switch self {
        case .class, .struct, .enum, .actor, .protocol, .extension: true
        default: false
        }
    }
}

extension TypeSyntax {
    /// Where the index records a reference to the declaration the type names, or defines an extension of it.
    fileprivate var namePosition: AbsolutePosition {
        if let attributed = self.as(AttributedTypeSyntax.self) {
            attributed.baseType.namePosition
        } else if let identifier = self.as(IdentifierTypeSyntax.self) {
            identifier.name.positionAfterSkippingLeadingTrivia
        } else if let member = self.as(MemberTypeSyntax.self) {
            member.name.positionAfterSkippingLeadingTrivia
        } else if let optional = self.as(OptionalTypeSyntax.self) {
            optional.questionMark.positionAfterSkippingLeadingTrivia
        } else {
            positionAfterSkippingLeadingTrivia
        }
    }
}

extension PatternSyntax {
    /// The identifiers the pattern binds, in source order.
    var nameTokens: [TokenSyntax] {
        tokens(viewMode: .sourceAccurate).filter { $0.parent?.is(IdentifierPatternSyntax.self) == true }
    }
}

extension TokenSyntax {
    /// The token's text without backticks.
    var name: String {
        identifier?.name ?? text
    }

    /// Whether the token names an operator, whose arguments are passed without labels.
    fileprivate var isOperator: Bool {
        switch tokenKind {
        case .binaryOperator, .prefixOperator, .postfixOperator: true
        default: false
        }
    }

    /// The name a declaration of this token binds; `nil` for `_`.
    var boundName: String? {
        tokenKind == .wildcard ? nil : name
    }
}

extension SyntaxProtocol {
    /// Where the node's text ends, less a trailing comma that separates it from the next element of its list.
    fileprivate var endBeforeTrailingComma: AbsolutePosition {
        let last = lastToken(viewMode: .sourceAccurate)
        let beforeComma = last?.tokenKind == .comma ? last?.previousToken(viewMode: .sourceAccurate) : last
        return beforeComma?.endPositionBeforeTrailingTrivia ?? endPositionBeforeTrailingTrivia
    }

    /// Whether the node is written in an `#if` clause's condition.
    fileprivate var isInCondition: Bool {
        sequence(first: Syntax(self), next: \.parent).contains { syntax in
            syntax.parent?.as(IfConfigClauseSyntax.self)?.condition?.id == syntax.id
        }
    }
}

extension SyntaxProtocol {
    /// Whether the node is written in code: a function or accessor body, a closure, a `switch` case, or a getter
    /// written as bare braces.
    var isInCode: Bool {
        var current = parent
        while let node = current {
            if node.is(CodeBlockSyntax.self) || node.is(ClosureExprSyntax.self) || node.is(SwitchCaseSyntax.self) {
                return true
            }
            if case .getter = node.as(AccessorBlockSyntax.self)?.accessors {
                return true
            }
            current = node.parent
        }
        return false
    }
}

extension TypeSyntax {
    /// The names the type writes unqualified, in source order.
    fileprivate var names: [String] {
        tokens(viewMode: .sourceAccurate).filter { $0.parent?.as(IdentifierTypeSyntax.self)?.name.id == $0.id }
            .map(\.name)
    }

    /// The specifiers written before the type, as `isolated` in `isolated (any Actor)?`.
    fileprivate var specifiers: [String] {
        guard let attributed = self.as(AttributedTypeSyntax.self) else {
            return []
        }
        return (Array(attributed.specifiers) + Array(attributed.lateSpecifiers)).map(\.trimmedDescription)
    }

    /// The type less the specifiers and attributes written before it.
    fileprivate var withoutSpecifiers: TypeSyntax {
        self.as(AttributedTypeSyntax.self)?.baseType ?? self
    }
}

extension ExprSyntax {
    /// The expression inside any parentheses around it.
    fileprivate var unparenthesized: ExprSyntax {
        guard let tuple = self.as(TupleExprSyntax.self), tuple.elements.count == 1, let only = tuple.elements.first,
            only.label == nil
        else {
            return self
        }
        return only.expression.unparenthesized
    }

    /// For a type written in sugar, as `T?`, `[T]` or `[K: V]`: the sugar, and the type it wraps first.
    fileprivate var sugar: (SugaredTypeCall.Sugar, wrapped: ExprSyntax)? {
        if let optional = self.as(OptionalChainingExprSyntax.self) {
            return (.optional, optional.expression)
        }
        if let array = self.as(ArrayExprSyntax.self), array.elements.count == 1, let element = array.elements.first {
            return (.array, element.expression)
        }
        if let dictionary = self.as(DictionaryExprSyntax.self), case .elements(let elements) = dictionary.content,
            elements.count == 1, let element = elements.first
        {
            return (.dictionary, element.key)
        }
        return nil
    }

    /// Where the index records a reference to the declaration the type this expression writes names, or to the first
    /// type it wraps: the last name of a name, of a qualified name or of a generic type's name, and inside sugar or a
    /// tuple type, its first type's; `nil` for an expression that writes no type by name.
    fileprivate var typeNamePosition: AbsolutePosition? {
        let expression = unparenthesized
        if let reference = expression.as(DeclReferenceExprSyntax.self), reference.argumentNames == nil {
            switch reference.baseName.tokenKind {
            case .identifier, .keyword(.Self):
                return reference.baseName.positionAfterSkippingLeadingTrivia
            default:
                return nil
            }
        }
        if let access = expression.as(MemberAccessExprSyntax.self), access.base?.typeNamePosition != nil,
            case .identifier = access.declName.baseName.tokenKind
        {
            return access.declName.baseName.positionAfterSkippingLeadingTrivia
        }
        if let generic = expression.as(GenericSpecializationExprSyntax.self) {
            return generic.expression.typeNamePosition
        }
        if let (_, wrapped) = expression.sugar {
            return wrapped.typeNamePosition
        }
        return expression.as(TupleExprSyntax.self)?.elements.first?.expression.typeNamePosition
    }
}
