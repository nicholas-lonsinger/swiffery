/// What the USR of a Swift variable, function, initializer, subscript or enum case shows of its type and of what it is
/// declared in, and what the USR of a type shows of it.
///
/// A Swift declaration's USR is its mangled name with `s:` in place of `$s`, and one of these spells its type in full,
/// as the compiler inferred it where the code does not write it, its Swift typealiases resolved, with each retroactive
/// conformance a generic argument meets its parameter's requirements with. The reader follows the grammar of the Swift
/// ABI's `Mangling.rst` for such a declaration of a module, a type or an extension, and for a nominal type; a USR with
/// an operator it does not read, as a pack expansion's or an operator function's, it reads nothing of, nor one that
/// repeats a node more than `swift-demangle` 6.4.2 does.
enum DeclarationTypes {
    /// What the USR of the variable, function, initializer, subscript or enum case `usr` spells; `nil` for a USR of
    /// another symbol, or that spells what the reader does not read.
    static func declarationType(_ usr: String) -> DeclarationType? {
        guard usr.hasPrefix("s:") else {
            return nil
        }
        var reader = Reader(Array(usr.utf8.dropFirst(2)))
        return reader.declarationType()
    }

    /// Whether `usr` is that of a Swift struct, class, enum, protocol or typealias declared in a type or in an
    /// extension of one.
    static func isTypeMember(_ usr: String) -> Bool {
        guard usr.hasPrefix("s:") else {
            return false
        }
        var reader = Reader(Array(usr.utf8.dropFirst(2)))
        return reader.nominalTypeContext().map { !$0.isEmpty } ?? false
    }

    /// The struct, class, enum, protocol or typealias whose USR is `usr` and whose name is `name`, as the type of a
    /// declaration names it; `nil` for a USR of another symbol, or that spells what the reader does not read.
    ///
    /// A mangling names a Clang type by the name its USR gives it, in the module `__C`, and a Swift type that has a
    /// Clang USR, as an `@objc` class does, by its Swift name in the module the USR gives.
    static func nominalType(usr: String, name: String) -> NominalType? {
        if usr.hasPrefix("s:") {
            var reader = Reader(Array(usr.utf8.dropFirst(2)))
            return reader.nominalType()
        }
        guard usr.hasPrefix("c:") else {
            return nil
        }
        var rest = usr.dropFirst(2)
        var module = "__C"
        if rest.hasPrefix("@M@") {
            let path = rest.dropFirst(3)
            guard let end = path.firstIndex(of: "@") else {
                return nil
            }
            module = String(path[..<end])
            rest = path[end...]
            if rest.hasPrefix("@objc(") {
                rest = rest.dropFirst()
            }
        }
        for prefix in ["objc(cs)", "objc(pl)", "@S@", "@U@", "@E@", "@SA@", "@UA@", "@EA@", "@T@"]
        where rest.hasPrefix(prefix) {
            let clangName = rest.dropFirst(prefix.count)
            guard !clangName.isEmpty, !clangName.contains(where: { "@#$()<>:".contains($0) }) else {
                return nil
            }
            return NominalType(name: module == "__C" ? String(clangName) : name, modules: [module])
        }
        return nil
    }
}

/// What a declaration's USR spells.
struct DeclarationType {
    /// The structs, classes, enums, protocols and typealiases its type names, its own generic requirements included.
    let types: Set<NominalType>
    /// The types of the conformances it spells: those its generic arguments meet their parameters' requirements with
    /// where a module that declares neither the type nor the protocol declares the conformance, and those such a
    /// conformance's conditional requirements are met with.
    let conformingTypes: Set<NominalType>
    /// The types it is declared in, as a member's type, and those the requirements of an extension it is a member of
    /// name.
    let context: Set<NominalType>
    /// The classes among all of these.
    let classes: Set<NominalType>
    /// The generic types its type binds to generic arguments, as `Array` in `[Int]`, and those they are nested in, its
    /// own generic requirements included.
    let boundGenerics: Set<NominalType>
    /// Those the requirements of an extension it is a member of bind.
    let contextBoundGenerics: Set<NominalType>
    /// Whether it names a member of a generic parameter, as `Element` in `func first<S: Sequence>(of: S) ->
    /// S.Element`, which a concrete type's conformance gives one of its type witnesses for.
    let namesAssociatedType: Bool
    /// Whether it is a protocol's requirement.
    let isRequirement: Bool
}

/// A struct, class, enum, protocol or typealias as a mangled name spells it.
///
/// Two types of a module can share a name, one nested in another type or private to a file, and then compare equal.
struct NominalType: Hashable {
    /// Its name as written, or the standard substitution that stands for it, as `Si` for `Swift.Int`.
    let name: String
    /// The modules one of which declares it: its context's module, and that of each extension around it.
    let modules: Set<String>
}

/// A type as far as the reader keeps it.
private struct ReadType {
    /// The nominal types it names, those it is nested in included.
    var nominals: Set<NominalType> = []
    /// The types of the conformances it spells.
    var conforming: Set<NominalType> = []
    /// The classes among the types it names and those of its conformances.
    var classes: Set<NominalType> = []
    /// The generic types it binds to generic arguments, and those they are nested in.
    var boundGenerics: Set<NominalType> = []
    var namesAssociatedType = false
    /// For a nominal type itself, which can be a context: itself.
    var nominal: NominalType?
    var isProtocol = false

    static let empty = ReadType()

    static func named(_ name: String, in context: Context, kind: NominalKind) -> ReadType {
        let nominal = NominalType(name: name, modules: context.modules)
        return ReadType(
            nominals: context.nominals.union([nominal]),
            classes: context.classes.union(kind == .class ? [nominal] : []), nominal: nominal,
            isProtocol: kind == .protocol)
    }

    /// A type built of `parts`, which is not itself a nominal type.
    static func of(_ parts: [ReadType]) -> ReadType {
        parts.reduce(into: ReadType()) { whole, part in
            whole.nominals.formUnion(part.nominals)
            whole.conforming.formUnion(part.conforming)
            whole.classes.formUnion(part.classes)
            whole.boundGenerics.formUnion(part.boundGenerics)
            whole.namesAssociatedType = whole.namesAssociatedType || part.namesAssociatedType
        }
    }

    /// What a conformance of this type spells: the types this one names, as conforming types.
    var asConforming: ReadType {
        var conformance = self
        conformance.conforming.formUnion(nominals)
        conformance.nominals = []
        conformance.nominal = nil
        conformance.isProtocol = false
        return conformance
    }
}

private enum NominalKind {
    case `class`
    case `protocol`
    case other
}

/// What a declaration is nested in, as far as the reader keeps it: a module, a nominal type or an extension.
private struct Context {
    /// The modules one of which declares what it holds: its own, and that of each extension it is or is in.
    let modules: Set<String>
    /// The nominal types it is or is nested in.
    let nominals: Set<NominalType>
    /// The classes among them.
    var classes: Set<NominalType> = []
    /// What the requirements of the extension it is name.
    var requirements = ReadType.empty
    var isProtocol = false

    /// The standard library, which declares the types standard substitutions stand for.
    static let swift = Context(modules: ["Swift"], nominals: [])
}

/// A node of the demangler's stack, as far as the reader keeps it.
private enum Node {
    case identifier(String)
    case module(String)
    case type(ReadType)
    /// A private or local declaration's name.
    case declarationName(String)
    case `extension`(Context)
    case emptyList
    case firstElementMarker
    case variadicMarker
    /// An attribute of the function type that follows, with the type it names, as a global actor's.
    case functionAttribute(ReadType)
    /// A generic requirement, with the types it names.
    case requirement(ReadType)
    /// A generic signature, with the types its requirements name.
    case genericSignature(ReadType)
    /// A conformance, with what it spells.
    case conformance(ReadType)
    /// The protocol of a conformance declared in the conforming type's module or the protocol's.
    case conformanceReference
    /// A conformance a generic argument meets its parameter's requirement with, declared in a module that declares
    /// neither the argument nor the protocol.
    case retroactiveConformance(ReadType)
    /// A variable, function, initializer, subscript or enum case, with its type and its context.
    case declaration(ReadType, Context)
}

/// A demangler of the operators a declaration's USR spells, as the Swift runtime's own reads them: a stack of nodes,
/// each operator popping its operands, and the nodes it remembers for later operators to refer to.
private struct Reader {
    private let text: [UInt8]
    private var position = 0
    private var stack: [Node] = []
    private var substitutions: [Node] = []
    /// The words of the identifiers read so far, for an identifier to repeat.
    private var words: [[UInt8]] = []

    /// The most times a mangling repeats a node, as `S2048i` does `Si`, that `swift-demangle` 6.4.2 reads.
    private static let maximumRepeatCount = 2048

    init(_ text: [UInt8]) {
        self.text = text
    }

    /// What the variable, function, initializer, subscript or enum case the text spells, which may be static, shows.
    mutating func declarationType() -> DeclarationType? {
        guard readAll(), stack.count == 1, case .declaration(let type, let context) = stack[0] else {
            return nil
        }
        let contextTypes = context.nominals.union(context.requirements.nominals).union(context.requirements.conforming)
        return DeclarationType(
            types: type.nominals, conformingTypes: type.conforming.union(context.requirements.conforming),
            context: contextTypes, classes: type.classes.union(context.classes).union(context.requirements.classes),
            boundGenerics: type.boundGenerics, contextBoundGenerics: context.requirements.boundGenerics,
            namesAssociatedType: type.namesAssociatedType || context.requirements.namesAssociatedType,
            isRequirement: context.isProtocol)
    }

    /// The nominal type the text spells.
    mutating func nominalType() -> NominalType? {
        guard readAll(), stack.count == 1, case .type(let type) = stack[0] else {
            return nil
        }
        return type.nominal
    }

    /// The nominal types the nominal type the text spells is nested in.
    mutating func nominalTypeContext() -> Set<NominalType>? {
        guard readAll(), stack.count == 1, case .type(let type) = stack[0], let nominal = type.nominal else {
            return nil
        }
        return type.nominals.subtracting([nominal])
    }

    /// Whether every operator of the text reads.
    private mutating func readAll() -> Bool {
        while position < text.count {
            guard let node = readOperator() else {
                return false
            }
            stack.append(node)
        }
        return true
    }

    private var next: UInt8? {
        position < text.count ? text[position] : nil
    }

    private mutating func take() -> UInt8? {
        defer { position += 1 }
        return next
    }

    private mutating func take(_ character: Character) -> Bool {
        guard next == character.asciiValue else {
            return false
        }
        position += 1
        return true
    }

    // MARK: Operators

    private mutating func readOperator() -> Node? {
        guard let character = take() else {
            return nil
        }
        switch Character(UnicodeScalar(character)) {
        case "0"..."9":
            position -= 1
            return identifier()
        case "A": return multiSubstitution()
        case "C": return nominal(.class)
        case "E": return extensionContext()
        case "F": return function()
        case "G": return boundGeneric()
        case "H": return conformance()
        case "K": return .functionAttribute(.empty)
        case "L": return localName()
        case "O", "V", "a": return nominal(.other)
        case "P": return nominal(.protocol)
        case "Q": return archetype()
        case "R": return requirement()
        case "S": return standardSubstitution()
        case "X": return specialType()
        case "Y": return typeAnnotation()
        case "Z":
            guard case .declaration? = stack.last else {
                return nil
            }
            return stack.removeLast()
        case "c": return functionType()
        case "d": return .variadicMarker
        case "f": return initializer()
        case "g": return retroactiveConformance()
        case "i": return subscriptDeclaration()
        case "h", "m", "n", "z": return popType().map { .type(.of([$0])) }
        case "l": return genericSignature(hasParameterCounts: false)
        case "o": return operatorName()
        case "p": return protocolList().map { .type($0) }
        case "q": return genericParameter() ? .type(.empty) : nil
        case "r": return genericSignature(hasParameterCounts: true)
        case "s": return .module("Swift")
        case "t": return tuple()
        case "u": return genericType()
        case "v": return variable()
        case "x": return .type(.empty)
        case "y": return .emptyList
        case "_": return .firstElementMarker
        case "$": return integerType()
        default: return nil
        }
    }

    // MARK: Numbers and names

    private mutating func natural() -> Int? {
        let start = position
        while let digit = next, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(digit) {
            position += 1
        }
        guard position > start, position - start < 10 else {
            return nil
        }
        return Int(String(decoding: text[start..<position], as: UTF8.self))
    }

    /// `_` for 0, or a number and `_` for that number plus 1.
    private mutating func index() -> Int? {
        if take("_") {
            return 0
        }
        guard let number = natural(), take("_") else {
            return nil
        }
        return number + 1
    }

    /// A length-prefixed identifier, which can repeat words of earlier ones, or, after `00`, one in Punycode, which
    /// gives none to later ones.
    private mutating func identifier() -> Node? {
        var repeatsWords = false
        var isPunycode = false
        if take("0") {
            if take("0") {
                isPunycode = true
            } else {
                repeatsWords = true
            }
        }
        var identifier: [UInt8] = []
        repeat {
            while repeatsWords, let letter = next, letter.isLetter {
                position += 1
                let word: Int
                if letter.isLowercase {
                    word = Int(letter - UInt8(ascii: "a"))
                } else {
                    word = Int(letter - UInt8(ascii: "A"))
                    repeatsWords = false
                }
                guard word < words.count else {
                    return nil
                }
                identifier += words[word]
            }
            if take("0") {
                break
            }
            guard let count = natural(), count > 0 else {
                return nil
            }
            // An encoding that starts with a digit or `_` is written after a `_`.
            if isPunycode {
                _ = take("_")
            }
            guard position + count <= text.count else {
                return nil
            }
            let slice = Array(text[position..<position + count])
            position += count
            if isPunycode {
                guard let decoded = Punycode.decoded(slice) else {
                    return nil
                }
                identifier += decoded
            } else {
                identifier += slice
                remember(wordsOf: slice)
            }
        } while repeatsWords
        guard !identifier.isEmpty else {
            return nil
        }
        let node = Node.identifier(String(decoding: identifier, as: UTF8.self))
        substitutions.append(node)
        return node
    }

    /// Adds the words of an identifier's spelled-out part to those later identifiers can repeat: each run of at least
    /// two characters that starts with neither a digit nor `_` and ends before a `_`, its end, or an uppercase letter
    /// after a character that is not one.
    private mutating func remember(wordsOf slice: [UInt8]) {
        var start: Int?
        for index in 0...slice.count {
            let character = index < slice.count ? slice[index] : 0
            if let wordStart = start,
                character == UInt8(ascii: "_") || character == 0
                    || (!slice[index - 1].isUppercase && character.isUppercase)
            {
                if index - wordStart >= 2 && words.count < 26 {
                    words.append(Array(slice[wordStart..<index]))
                }
                start = nil
            }
            if start == nil, character != 0, character != UInt8(ascii: "_"),
                !(UInt8(ascii: "0")...UInt8(ascii: "9")).contains(character)
            {
                start = index
            }
        }
    }

    /// `A` and letters, each a node remembered earlier, after a number of times to repeat it; or `A`, a number and `_`
    /// for one remembered after the first 26.
    private mutating func multiSubstitution() -> Node? {
        var count: Int?
        while let character = take() {
            if character.isLowercase || character.isUppercase {
                let index = Int(character - (character.isLowercase ? UInt8(ascii: "a") : UInt8(ascii: "A")))
                let repeats = count ?? 1
                guard index < substitutions.count, repeats <= Self.maximumRepeatCount else {
                    return nil
                }
                for _ in 0..<max(repeats - 1, 0) {
                    stack.append(substitutions[index])
                }
                if character.isUppercase {
                    return substitutions[index]
                }
                stack.append(substitutions[index])
                count = nil
            } else if character == UInt8(ascii: "_") {
                let index = (count ?? -1) + 27
                guard index < substitutions.count else {
                    return nil
                }
                return substitutions[index]
            } else {
                position -= 1
                guard let number = natural() else {
                    return nil
                }
                count = number
            }
        }
        return nil
    }

    // MARK: Contexts

    private mutating func popType() -> ReadType? {
        guard case .type(let type)? = stack.last else {
            return nil
        }
        stack.removeLast()
        return type
    }

    private mutating func popDeclarationName() -> String? {
        switch stack.last {
        case .identifier(let name)?, .declarationName(let name)?:
            stack.removeLast()
            return name
        default:
            return nil
        }
    }

    /// The context on top of the stack: a module, a nominal type or an extension.
    private mutating func popContext() -> Context? {
        switch stack.last {
        case .identifier(let name)?, .module(let name)?:
            stack.removeLast()
            return Context(modules: [name], nominals: [])
        case .type(let type)?:
            guard let nominal = type.nominal else {
                return nil
            }
            stack.removeLast()
            return Context(
                modules: nominal.modules, nominals: type.nominals, classes: type.classes, isProtocol: type.isProtocol)
        case .extension(let context)?:
            stack.removeLast()
            return context
        default:
            return nil
        }
    }

    private mutating func nominal(_ kind: NominalKind) -> Node? {
        guard let name = popDeclarationName(), let context = popContext() else {
            return nil
        }
        let node = Node.type(.named(name, in: context, kind: kind))
        substitutions.append(node)
        return node
    }

    /// A protocol: a type that is one, or its context and its name.
    private mutating func popProtocol() -> ReadType? {
        if let type = popType() {
            return type.isProtocol ? type : nil
        }
        guard let name = popDeclarationName(), let context = popContext() else {
            return nil
        }
        return .named(name, in: context, kind: .protocol)
    }

    /// The extended type, the extension's module, and any generic signature, then `E`.
    private mutating func extensionContext() -> Node? {
        var requirements = ReadType.empty
        if case .genericSignature(let named)? = stack.last {
            stack.removeLast()
            requirements = named
        }
        let module: String
        switch stack.last {
        case .identifier(let name)?, .module(let name)?:
            module = name
        default:
            return nil
        }
        stack.removeLast()
        guard let extended = popType(), let nominal = extended.nominal else {
            return nil
        }
        return .extension(
            Context(
                modules: nominal.modules.union([module]), nominals: extended.nominals, classes: extended.classes,
                requirements: requirements))
    }

    /// `LL` for a private declaration's name and discriminator, `Ll` for a discriminator alone, or an index for a
    /// local declaration's name.
    private mutating func localName() -> Node? {
        if take("L") || take("l") {
            guard case .identifier(let discriminator)? = stack.last else {
                return nil
            }
            stack.removeLast()
            guard text[position - 1] == UInt8(ascii: "L") else {
                return .declarationName(discriminator)
            }
            return popDeclarationName().map { .declarationName($0) }
        }
        guard index() != nil, let name = popDeclarationName() else {
            return nil
        }
        return .declarationName(name)
    }

    // MARK: Types

    private mutating func standardSubstitution() -> Node? {
        if take("o") {
            return .module("__C")
        }
        if take("C") {
            return .module("__C_Synthesized")
        }
        if take("g") {
            guard let wrapped = popType() else {
                return nil
            }
            let optional = ReadType.named("Sq", in: .swift, kind: .other)
            var type = ReadType.of([optional, wrapped])
            type.boundGenerics.formUnion(optional.nominals)
            let node = Node.type(type)
            substitutions.append(node)
            return node
        }
        let count = natural() ?? 1
        let concurrency = take("c")
        guard count <= Self.maximumRepeatCount, let letter = take(), letter.isLetter else {
            return nil
        }
        let protocols = concurrency ? Self.concurrencyProtocols : Self.standardProtocols
        let name = (concurrency ? "Sc" : "S") + String(UnicodeScalar(letter))
        let node = Node.type(.named(name, in: .swift, kind: protocols.contains(letter) ? .protocol : .other))
        for _ in 0..<max(count - 1, 0) {
            stack.append(node)
        }
        return node
    }

    /// The letters that stand for protocols of the standard library after `S`, and of `_Concurrency` after `Sc`.
    private static let standardProtocols = Set("BEeFGHjKkLlMmQTtUXxYyZz".utf8)
    private static let concurrencyProtocols = Set("AFfhIi".utf8)

    /// The type, its generic arguments, each list but the last followed by `_`, and the retroactive conformances they
    /// meet their parameters' requirements with, then `G`.
    private mutating func boundGeneric() -> Node? {
        var conformances: [ReadType] = []
        while case .retroactiveConformance(let conformance)? = stack.last {
            stack.removeLast()
            conformances.append(conformance)
        }
        var arguments: [ReadType] = []
        while true {
            while let argument = popType() {
                arguments.append(argument)
            }
            if case .emptyList? = stack.last {
                stack.removeLast()
                break
            }
            guard case .firstElementMarker? = stack.last else {
                return nil
            }
            stack.removeLast()
        }
        guard let base = popType(), base.nominal != nil else {
            return nil
        }
        var type = ReadType.of([base] + arguments + conformances)
        // A nested type is bound to the arguments of the generic types around it, as `Outer<Int>.Inner` is.
        type.boundGenerics.formUnion(base.nominals)
        let node = Node.type(type)
        substitutions.append(node)
        return node
    }

    private mutating func tuple() -> Node? {
        if case .emptyList? = stack.last {
            stack.removeLast()
            return .type(.empty)
        }
        var elements: [ReadType] = []
        while true {
            var isFirst = false
            if case .firstElementMarker? = stack.last {
                stack.removeLast()
                isFirst = true
            }
            if case .variadicMarker? = stack.last {
                stack.removeLast()
            }
            if case .identifier? = stack.last {
                stack.removeLast()
            }
            guard let element = popType() else {
                return nil
            }
            elements.append(element)
            if isFirst {
                return .type(.of(elements))
            }
        }
    }

    /// The result, the parameters and the attributes, then `c`.
    private mutating func functionType() -> Node? {
        var parts: [ReadType] = []
        while case .functionAttribute(let named)? = stack.last {
            stack.removeLast()
            parts.append(named)
        }
        for _ in 0..<2 {
            if case .emptyList? = stack.last {
                stack.removeLast()
            } else if let type = popType() {
                parts.append(type)
            } else {
                return nil
            }
        }
        return .type(.of(parts))
    }

    private mutating func typeAnnotation() -> Node? {
        guard let character = take() else {
            return nil
        }
        switch Character(UnicodeScalar(character)) {
        case "A", "C", "T", "a", "b":
            return .functionAttribute(.empty)
        case "K", "c":
            return popType().map { .functionAttribute(.of([$0])) }
        case "i", "k", "t", "u":
            return popType().map { .type(.of([$0])) }
        default:
            return nil
        }
    }

    private mutating func specialType() -> Node? {
        guard let character = take() else {
            return nil
        }
        switch Character(UnicodeScalar(character)) {
        case "A", "B", "C", "E", "K", "L", "f":
            return functionType()
        case "D", "o", "p", "u", "w":
            return popType().map { .type(.of([$0])) }
        case "M", "m":
            guard take("t") || take("T") || take("o"), let instance = popType() else {
                return nil
            }
            return .type(.of([instance]))
        case "c":
            guard let superclass = popType(), let protocols = protocolList() else {
                return nil
            }
            return .type(.of([protocols, superclass]))
        case "l":
            return protocolList().map { .type($0) }
        case "P":
            return constrainedExistential()
        default:
            return nil
        }
    }

    /// The protocols of an existential, the first followed by `_`, or none.
    private mutating func protocolList() -> ReadType? {
        if case .emptyList? = stack.last {
            stack.removeLast()
            return .empty
        }
        var protocols: [ReadType] = []
        while true {
            var isFirst = false
            if case .firstElementMarker? = stack.last {
                stack.removeLast()
                isFirst = true
            }
            guard let protocolType = popProtocol() else {
                return nil
            }
            protocols.append(protocolType)
            if isFirst {
                return .of(protocols)
            }
        }
    }

    /// `q` and the parameter's index: `d`, a depth and an index; `z` for the first; `s` for a constrained
    /// existential's `Self`; or an index.
    private mutating func genericParameter() -> Bool {
        if take("d") {
            return index() != nil && index() != nil
        }
        return take("z") || take("s") || index() != nil
    }

    /// `$`, `n` for a negative one, and an index: the value of an integer generic parameter, as `[2 of Int]` has.
    private mutating func integerType() -> Node? {
        _ = take("n")
        return index() == nil ? nil : .type(.empty)
    }

    private mutating func genericType() -> Node? {
        guard case .genericSignature(let requirements)? = stack.last else {
            return nil
        }
        stack.removeLast()
        return popType().map { .type(.of([$0, requirements])) }
    }

    private mutating func archetype() -> Node? {
        guard let character = take() else {
            return nil
        }
        switch Character(UnicodeScalar(character)) {
        case "r":
            return .type(.empty)
        case "R":
            return index() == nil ? nil : .type(.empty)
        case "X", "Y", "Z", "x", "y", "z":
            if "Yy".utf8.contains(character), !genericParameter() {
                return nil
            }
            guard let member = dependentMember(compound: character.isUppercase, onPopped: "Xx".utf8.contains(character))
            else {
                return nil
            }
            let node = Node.type(member)
            substitutions.append(node)
            return node
        default:
            return nil
        }
    }

    /// A member of a generic parameter or of a popped type, through one associated type or, `compound`, through each
    /// of several, the first followed by `_`.
    private mutating func dependentMember(compound: Bool, onPopped: Bool) -> ReadType? {
        var parts: [ReadType] = []
        while true {
            var isFirst = !compound
            if compound, case .firstElementMarker? = stack.last {
                stack.removeLast()
                isFirst = true
            }
            guard let name = associatedTypeName() else {
                return nil
            }
            parts.append(name)
            if isFirst {
                break
            }
        }
        if onPopped {
            guard let base = popType() else {
                return nil
            }
            parts.append(base)
        }
        var member = ReadType.of(parts)
        member.namesAssociatedType = true
        return member
    }

    /// An associated type's name, and the protocol before it if one is written.
    private mutating func associatedTypeName() -> ReadType? {
        var named = ReadType.empty
        if case .type(let type)? = stack.last {
            guard type.isProtocol else {
                return nil
            }
            stack.removeLast()
            named = type
        }
        guard case .identifier? = stack.last else {
            return nil
        }
        stack.removeLast()
        return named
    }

    /// The protocol list it constrains, then the requirements on its `Self`, the first followed by `_`.
    private mutating func constrainedExistential() -> Node? {
        var parts: [ReadType] = []
        while true {
            var isFirst = false
            if case .firstElementMarker? = stack.last {
                stack.removeLast()
                isFirst = true
            }
            guard case .requirement(let named)? = stack.last else {
                return nil
            }
            stack.removeLast()
            parts.append(named)
            if isFirst {
                break
            }
        }
        guard let base = popType() else {
            return nil
        }
        return .type(.of([base] + parts))
    }

    // MARK: Generic signatures

    /// `R`, what it constrains and how, after the types it names.
    private mutating func requirement() -> Node? {
        guard let character = take() else {
            return nil
        }
        var named: [ReadType] = []
        let constraint: UInt8
        switch Character(UnicodeScalar(character)) {
        case "b", "l", "s":
            constraint = character
            guard genericParameter() else {
                return nil
            }
        case "C", "M", "P", "T", "c", "m", "p", "t":
            constraint = character.isUppercase ? character + 32 : character
            guard genericParameter(), let member = dependentMember(compound: character.isUppercase, onPopped: false)
            else {
                return nil
            }
            substitutions.append(.type(member))
            named.append(member)
        case "B", "L", "Q", "S":
            constraint = character
            guard let subject = popType() else {
                return nil
            }
            named.append(subject)
        case "0"..."9", "_", "d", "z":
            position -= 1
            constraint = UInt8(ascii: "p")
            guard genericParameter() else {
                return nil
            }
        case "i":
            // The index of the protocol suppressed, as `Copyable`, before the parameter.
            guard index() != nil, genericParameter() else {
                return nil
            }
            return .requirement(.empty)
        case "I":
            guard index() != nil, let subject = popType() else {
                return nil
            }
            return .requirement(subject)
        default:
            return nil
        }
        switch Character(UnicodeScalar(constraint)) {
        case "p", "Q":
            guard let protocolType = popProtocol() else {
                return nil
            }
            named.append(protocolType)
        case "b", "B", "c", "s", "S", "t":
            guard let type = popType() else {
                return nil
            }
            named.append(type)
        default:
            guard let layout = take() else {
                return nil
            }
            switch Character(UnicodeScalar(layout)) {
            case "B", "C", "D", "N", "R", "T", "U":
                break
            case "e", "m":
                guard index() != nil else {
                    return nil
                }
            case "E", "M":
                guard index() != nil, index() != nil else {
                    return nil
                }
            default:
                return nil
            }
        }
        return .requirement(.of(named))
    }

    /// The requirements before it, and with `r`, the number of parameters at each depth, before `l`.
    private mutating func genericSignature(hasParameterCounts: Bool) -> Node? {
        if hasParameterCounts {
            while !take("l") {
                guard take("z") || index() != nil else {
                    return nil
                }
            }
        }
        var named: [ReadType] = []
        while case .requirement(let requirement)? = stack.last {
            stack.removeLast()
            named.append(requirement)
        }
        return .genericSignature(.of(named))
    }

    // MARK: Conformances

    /// A conformance: `C` for a concrete one, after its type, its protocol, `HP` or `Hp` for one declared in the
    /// type's module or the protocol's or else the module that declares it, and the conformances its conditional
    /// requirements are met with; `P` or `p` for that reference; `D`, `I` or `A` and an index for one of a generic
    /// parameter, inherited, or of an associated type; `X` for a pack's.
    private mutating func conformance() -> Node? {
        guard let character = take() else {
            return nil
        }
        switch Character(UnicodeScalar(character)) {
        case "C":
            guard let conditional = conformanceList() else {
                return nil
            }
            switch stack.last {
            case .conformanceReference?:
                stack.removeLast()
            case .identifier?, .module?:
                stack.removeLast()
                guard popProtocol() != nil else {
                    return nil
                }
            default:
                return nil
            }
            guard let type = popType() else {
                return nil
            }
            return .conformance(.of(conditional + [type.asConforming]))
        case "P", "p":
            return popProtocol() == nil ? nil : .conformanceReference
        case "D":
            guard index() != nil, popProtocol() != nil, let type = popType() else {
                return nil
            }
            return .conformance(type.asConforming)
        case "I":
            guard index() != nil, popProtocol() != nil, let inherited = popConformance() else {
                return nil
            }
            return .conformance(inherited)
        case "A":
            guard index() != nil, popProtocol() != nil, let type = popType(), let root = popConformance() else {
                return nil
            }
            return .conformance(.of([type.asConforming, root]))
        case "X":
            return conformanceList().map { .conformance(.of($0)) }
        default:
            return nil
        }
    }

    private mutating func popConformance() -> ReadType? {
        guard case .conformance(let spelled)? = stack.last else {
            return nil
        }
        stack.removeLast()
        return spelled
    }

    /// The conformances of a list, the first followed by `_`, or none, on top of the stack, which it pops.
    private mutating func conformanceList() -> [ReadType]? {
        if case .emptyList? = stack.last {
            stack.removeLast()
            return []
        }
        var conformances: [ReadType] = []
        while true {
            var isFirst = false
            if case .firstElementMarker? = stack.last {
                stack.removeLast()
                isFirst = true
            }
            guard let conformance = popConformance() else {
                return nil
            }
            conformances.append(conformance)
            if isFirst {
                return conformances
            }
        }
    }

    /// The conformance and `g`, then the index of the requirement it meets.
    private mutating func retroactiveConformance() -> Node? {
        guard let conformance = popConformance(), index() != nil else {
            return nil
        }
        return .retroactiveConformance(conformance)
    }

    // MARK: The declaration

    /// The function's or enum case's context, name, argument labels and type, its generic signature after it, then
    /// `F`.
    private mutating func function() -> Node? {
        var requirements = ReadType.empty
        if case .genericSignature(let named)? = stack.last {
            stack.removeLast()
            requirements = named
        }
        guard case .type(let type)? = functionType() else {
            return nil
        }
        return declaration(of: .of([type, requirements]), named: true)
    }

    /// `f` and `C` or `c`, after the initializer's context, argument labels, type and any private discriminator; or
    /// `D` or `d`, after a deinitializer's context.
    private mutating func initializer() -> Node? {
        guard let character = take() else {
            return nil
        }
        switch Character(UnicodeScalar(character)) {
        case "C", "c":
            guard let type = popUnnamedDeclarationType() else {
                return nil
            }
            return declaration(of: type, named: false)
        case "D", "d":
            return declaration(of: .empty, named: false)
        default:
            return nil
        }
    }

    /// `i` and `p`, the accessor that stands for the subscript itself, after its context, argument labels, type and
    /// any private discriminator.
    private mutating func subscriptDeclaration() -> Node? {
        guard let type = popUnnamedDeclarationType(), take("p") else {
            return nil
        }
        return declaration(of: type, named: false)
    }

    /// The type of an initializer or subscript, under the discriminator a private one has in place of a name.
    private mutating func popUnnamedDeclarationType() -> ReadType? {
        if case .declarationName? = stack.last {
            stack.removeLast()
        }
        return popType()
    }

    /// `o` and `i`, `p` or `P` after an operator's name, whose operator characters an identifier spells as letters.
    private mutating func operatorName() -> Node? {
        guard take("i") || take("p") || take("P"), case .identifier? = stack.last else {
            return nil
        }
        return stack.removeLast()
    }

    /// The declaration of `type` the rest of the stack holds: its context, its name if `named`, and argument labels.
    private mutating func declaration(of type: ReadType, named: Bool) -> Node? {
        let labels = stack.dropFirst(named ? 2 : 1)
        guard
            labels.allSatisfy({ label in
                switch label {
                case .identifier, .firstElementMarker, .emptyList: true
                default: false
                }
            })
        else {
            return nil
        }
        stack.removeLast(labels.count)
        guard !named || popDeclarationName() != nil, let context = popContext(), stack.isEmpty else {
            return nil
        }
        return .declaration(type, context)
    }

    // MARK: The variable

    /// The variable's context, name and type, then `v` and `p`, the accessor that stands for the variable itself.
    private mutating func variable() -> Node? {
        guard let type = popType(), take("p") else {
            return nil
        }
        // A variable of a function type that takes parameters writes an empty list of argument labels.
        if case .emptyList? = stack.last {
            stack.removeLast()
        }
        guard popDeclarationName() != nil, let context = popContext() else {
            return nil
        }
        return .declaration(type, context)
    }
}

/// The Punycode `Mangling.rst` writes an identifier with a character outside ASCII in: RFC 3492's, with `_` for its
/// delimiter, `a` to `z` and then `A` to `J` for its digits, and each ASCII character an identifier cannot hold moved
/// to `U+D800` plus its value.
private enum Punycode {
    private static let base = 36
    private static let minimumThreshold = 1
    private static let maximumThreshold = 26

    /// The UTF-8 of the identifier `encoded` spells; `nil` for text that is not such an encoding.
    static func decoded(_ encoded: [UInt8]) -> [UInt8]? {
        var output: [UInt32] = []
        var input = encoded[...]
        if let delimiter = input.lastIndex(of: UInt8(ascii: "_")) {
            for character in input[..<delimiter] {
                guard character < 0x80 else {
                    return nil
                }
                output.append(UInt32(character))
            }
            input = input[(delimiter + 1)...]
        }
        var codePoint = 0x80
        var index = 0
        var bias = 72
        while !input.isEmpty {
            let start = index
            var weight = 1
            var k = base
            while true {
                guard let character = input.popFirst(), let digit = digit(character),
                    digit <= (Int(Int32.max) - index) / weight
                else {
                    return nil
                }
                index += digit * weight
                let threshold = min(max(k - bias, minimumThreshold), maximumThreshold)
                if digit < threshold {
                    break
                }
                guard weight <= Int(Int32.max) / (base - threshold) else {
                    return nil
                }
                weight *= base - threshold
                k += base
            }
            bias = adapted(index - start, count: output.count + 1, isFirst: start == 0)
            codePoint += index / (output.count + 1)
            index %= output.count + 1
            guard (0x80...0x10FFFF).contains(codePoint) else {
                return nil
            }
            output.insert(UInt32(codePoint), at: index)
            index += 1
        }
        var decoded = ""
        for value in output {
            guard let scalar = Unicode.Scalar((0xD800..<0xD880).contains(value) ? value - 0xD800 : value) else {
                return nil
            }
            decoded.unicodeScalars.append(scalar)
        }
        return Array(decoded.utf8)
    }

    private static func digit(_ character: UInt8) -> Int? {
        if character.isLowercase {
            return Int(character - UInt8(ascii: "a"))
        }
        if (UInt8(ascii: "A")...UInt8(ascii: "J")).contains(character) {
            return Int(character - UInt8(ascii: "A")) + 26
        }
        return nil
    }

    private static func adapted(_ delta: Int, count: Int, isFirst: Bool) -> Int {
        var delta = isFirst ? delta / 700 : delta / 2
        delta += delta / count
        var k = 0
        while delta > ((base - minimumThreshold) * maximumThreshold) / 2 {
            delta /= base - minimumThreshold
            k += base
        }
        return k + (base - minimumThreshold + 1) * delta / (delta + 38)
    }
}

extension UInt8 {
    fileprivate var isLowercase: Bool {
        (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(self)
    }

    fileprivate var isUppercase: Bool {
        (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(self)
    }

    fileprivate var isLetter: Bool {
        isLowercase || isUppercase
    }
}
