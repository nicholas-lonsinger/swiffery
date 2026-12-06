/// What one Swift source file writes, read from its text alone.
public struct FileFacts: Sendable, Equatable, Codable {
    /// Every declaration written in the file, nested ones and local ones included, sorted by where their ranges
    /// start.
    ///
    /// Two declarations' ranges are disjoint or one contains the other, and no two start at one position.
    public let declarations: [Declaration]
    public let imports: [Import]
    /// Every `#if`, `#elseif` and `#else` clause in the file, in source order.
    public let clauses: [Clause]
    /// Every `// swiffery:` comment, in source order.
    public let directives: [Directive]
    /// Whether a statement that is neither a declaration nor a freestanding macro is written at file scope, in any
    /// `#if` clause.
    public let hasTopLevelCode: Bool

    /// The index in `declarations` of the innermost declaration whose range contains `position`.
    public func innermostDeclaration(containing position: Position) -> Int? {
        // The innermost container is the one that starts last, so search back from the last start at or before it.
        var low = 0
        var high = declarations.count
        while low < high {
            let middle = (low + high) / 2
            if declarations[middle].range.lowerBound <= position {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return declarations[..<low].lastIndex { $0.range.contains(position) }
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
    /// Whether the declaration is written inside a function body, a closure or other executable code, where the
    /// index gives it no symbol, though it does give one to each parameter of a local function.
    public let isLocal: Bool
    /// The attributes written on the declaration, those inside an `#if` in the attribute list included.
    public let attributes: [Attribute]
    public let modifiers: [Modifier]
    /// The inheritance clause's entries as written, such as `Equatable` or `@unchecked Sendable`.
    public let inheritance: [String]
    public let body: Body
    /// For a function, initializer, subscript, macro, enum case or accessor: the parameters in its parameter
    /// clause.
    public let parameters: [Parameter]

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
    /// The macro the default value expands, as `isolation` in `= #isolation`; `nil` for another default or none.
    public let defaultMacro: String?
}

public struct Attribute: Sendable, Equatable, Codable {
    /// The name after `@` as written, such as `objc`, `MainActor` or `Testing.Test`.
    public let name: String
    /// The text between the parentheses as written; `nil` without parentheses.
    public let arguments: String?
    /// The index in `clauses` of the innermost `#if` clause the attribute is written in.
    public let clause: Int?
}

public struct Modifier: Sendable, Equatable, Codable {
    /// The keyword, such as `private`, `static` or `override`.
    public let name: String
    /// The word in parentheses after it, as `set` in `private(set)`.
    public let detail: String?
}

public struct Import: Sendable, Equatable, Codable {
    /// The module, then for a scoped import the declaration, as written: `["Foundation", "Date"]` for
    /// `import struct Foundation.Date`.
    public let path: [String]
    /// The keyword of a scoped import, as `struct` in `import struct Foundation.Date`.
    public let kind: String?
    /// Where the module's name is, which the index records as a reference to the module.
    public let position: Position
    public let attributes: [Attribute]
    /// The modifiers before `import`, as `public` in `public import`.
    public let modifiers: [Modifier]
    /// The index in `clauses` of the innermost `#if` clause the import is written in.
    public let clause: Int?
}

/// One clause of an `#if` block: the code it encloses is compiled when its own condition holds and none of the
/// earlier clauses' conditions do.
public struct Clause: Sendable, Equatable, Codable {
    /// Where its `#if`, `#elseif` or `#else` is.
    public let position: Position
    /// The index in `clauses` of the clause its `#if` block is written in.
    public let parent: Int?
    /// `nil` for `#else`.
    public let condition: Condition?
    /// The conditions of the earlier clauses of the same `#if` block, in source order.
    public let excluded: [Condition]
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
