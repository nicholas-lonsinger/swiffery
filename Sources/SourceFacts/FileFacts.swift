/// What one Swift source file writes, read from its text alone.
public struct FileFacts: Sendable, Equatable, Codable {
    /// Every declaration written in the file, nested ones and local ones included, sorted by where their ranges
    /// start.
    ///
    /// Two declarations' ranges are disjoint or one contains the other, and no two start at one position.
    public let declarations: [Declaration]
    public let imports: [Import]
    /// Every `#if`, `#elseif` and `#else` clause in the file, in source order.
    ///
    /// Two clauses' ranges are disjoint or one contains the other.
    public let clauses: [Clause]
    /// Every `// swiffery:` comment, in source order.
    public let directives: [Directive]
    /// Whether a statement that is neither a declaration nor a freestanding macro is written at file scope, in any
    /// `#if` clause.
    public let hasTopLevelCode: Bool
    /// Each call of an initializer through a type written in sugar, in source order.
    public let sugaredTypeCalls: [SugaredTypeCall]
    /// Each member the code names after a `.`, in a type or an expression, or in a key path's property component, but
    /// `self` and a tuple element's index, which name no declaration; and each unqualified identifier or type name in a
    /// type's or an extension's body that may name a member of it.
    public let memberNames: [MemberName]
    /// Each closure expression, from its `{` to its `}`.
    public let closures: [Range<Position>]
    /// Each literal the code writes that the compiler can give a default type, outside `#if` conditions, in source
    /// order.
    public let literals: [Literal]
    /// Each type the code writes in sugar, or gives a value of without writing its name, outside `#if` conditions, in
    /// source order.
    public let impliedTypes: [ImpliedType]

    /// The index in `declarations` of the innermost declaration whose range contains `position`.
    public func innermostDeclaration(containing position: Position) -> Int? {
        declarations.innermost(containing: position, range: \.range)
    }

    /// The index in `clauses` of the innermost clause whose range contains `position`.
    public func innermostClause(containing position: Position) -> Int? {
        clauses.innermost(containing: position, range: \.range)
    }

    /// Whether a build without the compilation flag `flag` leaves out the code written in `clause`, or outside every
    /// clause when it is `nil`, whatever else holds: with `flag` unset, the condition under which the clause, or a
    /// clause around it, is compiled cannot hold.
    ///
    /// A clause is compiled when its own condition holds and that of no earlier clause of its block does. Each such
    /// condition is evaluated in three-valued logic, every condition but `flag` unknown; so one that fails only because
    /// two unknown conditions contradict each other, as `X && !X` does, is taken as one that may hold.
    public func isLeftOut(without flag: String, in clause: Int?) -> Bool {
        var current = clause
        while let index = current {
            let earlier = clauses[clauses[index].block..<index].filter { $0.block == clauses[index].block }
            let compiles = Condition.Expression.all(
                [clauses[index].condition?.expression ?? .boolean(true)]
                    + earlier.map { .not($0.condition?.expression ?? .boolean(true)) })
            if compiles.value(unsetting: flag) == false {
                return true
            }
            current = clauses[index].parent
        }
        return false
    }
}

extension Array {
    /// The index of the innermost element whose range contains `position`, for elements sorted by where their ranges
    /// start whose ranges nest or are disjoint.
    fileprivate func innermost(containing position: Position, range: (Element) -> Range<Position>) -> Int? {
        // The innermost container is the one that starts last, so search back from the last start at or before it.
        var low = 0
        var high = count
        while low < high {
            let middle = (low + high) / 2
            if range(self[middle]).lowerBound <= position {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return self[..<low].lastIndex { range($0).contains(position) }
    }
}

extension Condition.Expression {
    /// The expression's value when `flag` is unset; `nil` when it depends on anything else.
    fileprivate func value(unsetting flag: String) -> Bool? {
        switch self {
        case .flag(let name):
            name == flag ? false : nil
        case .boolean(let value):
            value
        case .not(let operand):
            operand.value(unsetting: flag).map(!)
        case .all(let operands):
            operands.reduce(true as Bool?) { conjunction, operand in
                switch (conjunction, operand.value(unsetting: flag)) {
                case (false, _), (_, false): false
                case (true, true): true
                default: nil
                }
            }
        case .any(let operands):
            operands.reduce(false as Bool?) { disjunction, operand in
                switch (disjunction, operand.value(unsetting: flag)) {
                case (true, _), (_, true): true
                case (false, false): false
                default: nil
                }
            }
        case .call, .unrecognized:
            nil
        }
    }
}

/// A place in source text as the index store gives one: a 1-based line, and a 1-based column counted in UTF-8 bytes.
public struct Position: Sendable, Hashable, Comparable, Codable {
    public let line: Int
    public let column: Int

    public init(line: Int, column: Int) {
        self.line = line
        self.column = column
    }

    public static func < (lhs: Position, rhs: Position) -> Bool {
        (lhs.line, lhs.column) < (rhs.line, rhs.column)
    }
}

public struct Declaration: Sendable, Equatable, Codable {
    public let kind: Kind
    /// The name as written, without backticks: an extension's extended type, `init`, `deinit`, `subscript`, or an
    /// accessor's keyword (`get` for a getter written as bare braces).
    public let name: String
    /// Where the index defines the declaration's symbol.
    ///
    /// The name; for an extension the extended type's last name, or the `?` or `[` of a sugared type; the `init`,
    /// `deinit`, `subscript` or accessor keyword; the `{` of a getter written as bare braces.
    public let namePosition: Position
    /// From the declaration's first token to the end of its last, comments around it excluded.
    ///
    /// Declarations that share syntax, as `var a = 1, b = 2` and `case a, b` do, divide it: the first takes the
    /// shared attributes, modifiers and keyword, and every name in a tuple pattern but the first takes only itself.
    public let range: Range<Position>
    /// The index in `declarations` of the declaration this one is written inside.
    public internal(set) var parent: Int?
    /// The index in `clauses` of the innermost `#if` clause the declaration is written in.
    public let clause: Int?
    /// Whether the declaration is written in code: a function body, a closure or other executable code, where the
    /// index gives it no symbol, though it does give one to each parameter of a local function.
    public let scope: Scope
    /// The attributes written on the declaration, those inside an `#if` in the attribute list included.
    public let attributes: [Attribute]
    public let modifiers: [Modifier]
    /// The inheritance clause's entries.
    public let inheritance: [InheritedType]
    /// The parts of its text that are not its interface: a body, a type's or an extension's member block, the
    /// accessors, and a variable's initial value where its type is written.
    public let implementation: [Range<Position>]
    /// For a variable whose type is not written, its initial value, whose type is the variable's.
    public let untypedInitialValue: Range<Position>?
    /// For a variable that stores its value and is written with no initial value: what it holds before an initializer
    /// gives it one, as its declaration writes it. `nil` for any other declaration.
    public let missingInitialValue: MissingInitialValue?
    /// The names of the generic parameters its own generic parameter clause declares, as `T` in `func f<T>()`.
    public let genericParameters: [String]
    /// The type written for a variable bound by a lone name, a function's or subscript's result type, the type a
    /// typealias names, or an associated type's default.
    public let type: TypeEvidence
    /// Where that type is written.
    public let typeRange: Range<Position>?
    /// The names that type writes unqualified, as `Element` in `[Element]` or in `Element.Index`.
    public let typeNames: [String]
    public let body: Body
    /// Whether the declaration is an initializer whose body calls `super.init` or `self.init`, other than in a
    /// declaration written inside it.
    public let delegates: Bool
    /// For a function, initializer, subscript, macro, enum case or accessor: the parameters in its parameter
    /// clause.
    public let parameters: [Parameter]

    public var isLocal: Bool {
        scope != .outsideCode
    }

    public enum Scope: Sendable, Equatable, Codable {
        /// At file scope, or in a type or extension declared there.
        case outsideCode
        /// In code, other than as a local function: a local type or variable, or a member of a local type.
        case inCode
        /// A function declared as a statement of code.
        case localFunction(LocalFunctionUse)
    }

    /// What a stored variable written with no initial value holds before an initializer gives it one.
    public enum MissingInitialValue: Sendable, Equatable, Codable {
        /// `nil`: it is a `var` bound by a lone name, whose type is written `T?` or `T!`, with no attribute.
        case startsAsNil
        /// Nothing its declaration writes: what an attribute's wrapper gives it is the wrapper's declaration's to say.
        case unset
    }

    /// How code that runs refers to a local function: code outside every local function, or a local function such
    /// code refers to.
    public enum LocalFunctionUse: Sendable, Equatable, Codable {
        /// Not at all: no code refers to it but itself, or other local functions such code does not refer to.
        case unreferenced
        /// Only as the function a call calls.
        case called
        /// Other than as a call's function, as when passed as an argument.
        case asValue
    }

    public enum Kind: String, Sendable, Codable {
        case `class`
        case `struct`
        case `enum`
        case actor
        case `protocol`
        case `extension`
        case function
        case initializer
        case deinitializer
        case `subscript`
        /// One name a `var` or `let` binds.
        case variable
        /// One element of a `case` declaration.
        case enumCase
        case `typealias`
        case associatedType
        /// An `infix`, `prefix` or `postfix operator` declaration, to which the index gives no symbol.
        case `operator`
        /// A `precedencegroup` declaration, to which the index gives no symbol.
        case precedenceGroup
        case macro
        case accessor
    }
}

/// The code written for a declaration to run.
public enum Body: Sendable, Hashable, Codable {
    /// None: a requirement, a stored property, a type, or any other declaration that runs no code of its own.
    case none
    /// Code whose only statement is a call, naming the called function as written, as in `fatalError` or
    /// `Swift.preconditionFailure`.
    ///
    /// A subscript's or variable's accessors count as one body when every one of them calls the same function.
    case onlyCall(String)
    /// Any other code, empty braces included.
    case code
}

public struct Parameter: Sendable, Equatable, Codable {
    /// The argument label; `nil` when the argument is passed without one.
    public let label: String?
    /// The name the declaration's body uses; `nil` when written `_` or not written.
    public let name: String?
    /// Where the index defines the parameter's symbol: its second name if written, else its first, else (an
    /// associated value written as a bare type) its type.
    public let position: Position
    /// Whether the declaration's body refers to the parameter; `nil` when the parameter has no name or the
    /// declaration has no body.
    public let isUsed: Bool?
    /// The type as written, less its specifiers and attributes; `nil` for an accessor's parameter, which is written
    /// without one.
    public let type: String?
    /// The names its type writes unqualified, as `Element` in `[Element]` or in `Element.Type`.
    public let typeNames: [String]
    /// The specifiers written before the type, as `isolated` in `isolated (any Actor)?` or `borrowing`.
    public let specifiers: [String]
    /// Whether an attribute is written on the parameter, which makes it a property wrapper's.
    public let isWrapped: Bool
    /// Whether a call passes it any number of arguments: it is variadic, or a parameter pack.
    public let isVariadic: Bool
    /// Its default value's expression; `nil` without one.
    public let defaultValue: Range<Position>?

    /// How many arguments a call passes it.
    public var arity: Arity {
        isVariadic ? .any : defaultValue == nil ? .one : .oneOrNone
    }

    public enum Arity: Sendable, Equatable, Codable {
        case one
        /// One, or none where it has a default value.
        case oneOrNone
        /// Any number, as for a variadic parameter or a parameter pack.
        case any
    }
}

/// A call of an initializer through a type written in sugar, `T?`, `[T]` or `[K: V]`, in parentheses or not:
/// `Foo?(count: 1)`, `([Foo])(count: 1)` or `[Foo].init(count: 1)`.
///
/// `T?(…)` calls an initializer of `Optional<T>`, one an extension of `Optional` or of a protocol it conforms to
/// declares, never `T`'s own: with only `T.init(a:)` declared, `T?(a: 1)` does not compile (`swiftc` 6.4.2).
public struct SugaredTypeCall: Sendable, Equatable, Codable {
    /// Where the type starts, inside any parentheses around it: where the index records a call through `[T]` or
    /// `[K: V]` written without parentheses, as a reference to the initializer without the call role.
    public let position: Position
    /// The outermost sugar, whose type's initializer the call calls.
    public let sugar: Sugar
    /// Where the index records a reference to the type the sugar wraps, or to the first of the types it wraps: the
    /// last name of `T` in `T?`, of `K` in `[K: V]`, of `A` in `(A, B)?`; `nil` where that type is written as no
    /// name, as `Any` is.
    public let wrappedType: Position?
    /// The arguments in the order written, trailing closures last; `nil` for a call written with `.init`.
    public let arguments: [Argument]?

    public enum Sugar: Sendable, Hashable, Codable, CaseIterable {
        case optional
        case array
        case dictionary
    }

    public enum Argument: Sendable, Equatable, Codable {
        /// An argument written in the parentheses, or a trailing closure after the first, with its label.
        case labeled(String?)
        /// The first trailing closure, whose label is the parameter's it is passed to.
        case trailingClosure
    }
}

public struct Attribute: Sendable, Equatable, Codable {
    /// The name after `@` as written, such as `objc`, `MainActor` or `Testing.Test`.
    public let name: String
    /// Where the index records a reference to the declaration the attribute names: its name, or the last name of a
    /// qualified one.
    public let position: Position
    /// From its `@` to the end of its arguments.
    public let range: Range<Position>
    /// The text between the parentheses as written; `nil` without parentheses.
    public let arguments: String?
    /// The index in `clauses` of the innermost `#if` clause the attribute is written in.
    public let clause: Int?
}

public struct InheritedType: Sendable, Equatable, Codable {
    /// The type as written, such as `Equatable` or `@unchecked Sendable`.
    public let name: String
    /// Where the index records a reference to the declaration the type names: its name, or the last name of a
    /// qualified one.
    public let position: Position
    /// The type as written, its generic arguments included.
    public let range: Range<Position>
}

public struct Modifier: Sendable, Equatable, Codable {
    /// The keyword, such as `private`, `static` or `override`.
    public let name: String
    /// The word in parentheses after it, as `set` in `private(set)`.
    public let detail: String?
    /// Where the keyword is.
    public let position: Position
}

public struct Import: Sendable, Equatable, Codable {
    /// The module, then for a scoped import the declaration, as written: `["Foundation", "Date"]` for
    /// `import struct Foundation.Date`.
    public let path: [String]
    /// The keyword of a scoped import, as `struct` in `import struct Foundation.Date`.
    public let kind: String?
    /// Where the module's name is, which the index records as a reference to the module.
    public let position: Position
    /// From the import's first token, its first attribute's if it has any, to the end of its last.
    public let range: Range<Position>
    public let attributes: [Attribute]
    /// The modifiers before `import`, as `public` in `public import`.
    public let modifiers: [Modifier]
    /// The index in `clauses` of the innermost `#if` clause the import is written in.
    public let clause: Int?
}

/// One clause of an `#if` block: the code it encloses is compiled when its own condition holds and none of the
/// earlier clauses' conditions do.
public struct Clause: Sendable, Equatable, Codable {
    /// From its `#if`, `#elseif` or `#else` to the end of the code it encloses.
    public let range: Range<Position>
    /// The index in `clauses` of the clause its `#if` block is written in.
    public let parent: Int?
    /// The index in `clauses` of its block's `#if` clause: the clauses of one block are those with the same `block`.
    public let block: Int
    /// `nil` for `#else`.
    public let condition: Condition?
    /// The names the code the clause encloses may refer to a declaration by, outside the `#if` blocks inside it: each
    /// identifier or operator other than a declaration's, a parameter's or a label's own name, as written without
    /// backticks; `init` and `Self` where they are referred to; and `subscript` where a subscript is called.
    public let names: Set<String>
    /// Whether the code it encloses is nothing but imports, and `#if` blocks whose clauses hold nothing else.
    public let holdsOnlyImports: Bool
}

public struct Condition: Sendable, Equatable, Codable {
    /// The condition as written less its comments, each removed with the space on one side of it.
    public let text: String
    public let expression: Expression

    public indirect enum Expression: Sendable, Equatable, Codable {
        /// A compilation flag, such as `DEBUG`.
        case flag(String)
        case boolean(Bool)
        case not(Expression)
        /// Operands of `&&`.
        case all([Expression])
        /// Operands of `||`.
        case any([Expression])
        /// A check such as `os(macOS)` or `canImport(Foo, _version: 2)`, with each argument written as `text` is.
        case call(String, arguments: [String])
        /// An expression no compiler accepts as a condition, written as `text` is.
        case unrecognized(String)
    }
}

/// A line comment beginning `// swiffery:`.
public struct Directive: Sendable, Equatable, Codable {
    /// Where the comment's `//` is.
    public let position: Position
    /// The comment as written.
    public let text: String
    /// What follows ` - ` after the command, if anything does.
    public let reason: String?
    public let effect: Effect

    public enum Effect: Sendable, Equatable, Codable {
        /// `ignore:all` as the file's first comment: the whole file.
        case file
        /// `ignore` on these declarations, by index in `declarations`, and everything written inside them.
        case declarations([Int])
        /// `ignore` on this import, by index in `imports`.
        case `import`(Int)
        /// `ignore:parameters` naming these parameters of these declarations.
        case parameters([String], of: [Int])
        /// A well-formed directive written where nothing takes it.
        case unattached
        /// The text after `swiffery:` is not a directive: an unknown verb, or `ignore:parameters` naming none.
        case malformed
        /// `ignore:parameters` naming parameters the declaration it is written on lacks.
        case missingParameters([String])
    }
}

/// A literal the compiler can give a default type: one of these kinds, which `#colorLiteral`, `#imageLiteral` and
/// `#fileLiteral` write too.
public struct Literal: Sendable, Equatable, Codable {
    public let kind: Kind
    /// Where it starts.
    public let position: Position

    public enum Kind: Sendable, Hashable, Codable, CaseIterable {
        case integer
        case float
        case boolean
        /// A string literal whose value is one extended grapheme cluster, which no interpolation writes.
        case character
        /// Any other string literal.
        case string
        case color
        case image
        case fileReference
    }
}

/// A type the code writes in sugar, or gives an expression whose type no name it writes spells.
public struct ImpliedType: Sendable, Equatable, Codable {
    public let kind: Kind
    /// Where the type or the expression starts.
    public let position: Position

    public enum Kind: Sendable, Hashable, Codable {
        /// `Array`'s: `[T]`, or an array literal.
        case array
        /// `Dictionary`'s: `[K: V]`, or a dictionary literal.
        case dictionary
        /// `Optional`'s: `T?` or `T!`, `nil`, optional chaining, `try?` or `as?`.
        case optional
        /// One of a module the standard library's or a platform's: a key path's, a regex literal's, `[n of T]`, or a
        /// built-in expression macro's, as `#line`'s.
        case standard
        /// Any type: a freestanding macro's expansion's, which the file does not hold.
        case macroExpansion
    }
}
