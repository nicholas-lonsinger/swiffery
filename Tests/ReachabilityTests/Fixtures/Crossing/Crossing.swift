// Compiled by two builds, the left with `CrossingLeft` and the right with `CrossingRight`. Each case is a rule one build
// gives, on declarations only the other build's code uses.

// Witnesses. Both builds' tools call `probing(_:)` with a conformer of their own.
public protocol Probe {
    func probe() -> Int
}

public func probing(_ value: some Probe) -> Int {
    value.probe()
}

// Only the left build conforms it, and only the right build's tool names it.
public struct LeftProbed { // expect left: unused struct 'LeftProbed'
    public init() {}

    public func probe() -> Int { // expect right: unused instance method 'probe()'
        1
    }
}

// Only the right build conforms it, and only the left build's tool names it.
public struct RightProbed { // expect right: unused struct 'RightProbed'
    public init() {}

    public func probe() -> Int { // expect left: unused instance method 'probe()'
        2
    }
}

// Both builds conform it; only the left build's tool calls the requirement, and only the right build's names the type.
public protocol Halved {
    func halve() -> Int // expect right: unused instance method 'halve()'
}

public func halving(_ value: some Halved) -> Int { // expect right: unused function 'halving(_:)'
    value.halve()
}

public struct HalfHalved: Halved { // expect left: unused struct 'HalfHalved'
    public init() {}

    public func halve() -> Int { // expect right: unused instance method 'halve()'
        3
    }
}

// A witness the compiler infers an associated type from in the right build, whose conformance the left build names
// the type for: only the left build's tool names the associated type, through the conforming type.
protocol Yielding { // expect right: unused protocol 'Yielding'
    associatedtype Yield // expect left: unused associated type 'Yield'
    func yielded() -> Yield // expect left: unused instance method 'yielded()'
}

struct SplitYielder: Yielding { // expect right: unused struct 'SplitYielder'
    #if LEFT
    typealias Yield = Int

    func yielded() -> Int { // expect left: unused instance method 'yielded()'
        1
    }
    #else
    func yielded() -> Int {
        2
    }
    #endif
}

public func yieldType() -> Any.Type { // expect right: unused function 'yieldType()'
    SplitYielder.Yield.self
}

// References: only the right build's tool calls it, and only the left build compiles the code that calls the helper.
public func rightCaller() -> Int { // expect left: unused function 'rightCaller()'
    #if LEFT
    leftHelper()
    #else
    0
    #endif
}

func leftHelper() -> Int { // expect left: unused function 'leftHelper()' // expect right: undecided function 'leftHelper()'
    1
}

// Membership: the member the left build's code calls keeps its extension, which declares the protocol.
protocol Marked {} // expect left: unused protocol 'Marked' // expect right: undecided protocol 'Marked'

extension Int: Marked {
    static func markedOnTheLeft() -> Int { // expect left: unused static method 'markedOnTheLeft()' // expect right: undecided static method 'markedOnTheLeft()'
        1
    }
}

public func rightCallerOfMarked() -> Int { // expect left: unused function 'rightCallerOfMarked()'
    #if LEFT
    Int.markedOnTheLeft()
    #else
    0
    #endif
}

// A conformance only the left build declares, of a type only the right build's tool names, to a protocol only the left
// build's tool names, whose extension's constraint names a protocol nothing else does.
public protocol Boxed {} // expect right: unused protocol 'Boxed'

protocol Constrained {} // expect left: unused protocol 'Constrained' // expect right: unused protocol 'Constrained'

public struct Box<Content> { // expect left: unused struct 'Box'
    public init() {}
}

// A written initializer that calls no other runs its superclass's `init()`, which each build declares apart, and
// without which the superclass has no initializer.
class Base { // expect left: undecided class 'Base'
    let base: Int

    #if LEFT
    init() { // expect left: unused initializer 'init()'
        base = 1
    }
    #else
    init() {
        base = 2
    }
    #endif
}

class Derived: Base { // expect left: unused class 'Derived'
    init(value: Int) {
        _ = value
    }
}

public func makeDerived() { // expect left: unused function 'makeDerived()'
    _ = Derived(value: 1)
}

// A subclass that writes no initializer inherits its superclass's, which each build declares apart.
class InheritedBase { // expect left: unused class 'InheritedBase'
    #if LEFT
    init(count: Int) {
        _ = count
    }
    #else
    init(count: Int) {
        _ = count
    }
    #endif
}

class Inheriting: InheritedBase {} // expect left: unused class 'Inheriting'

public func makeInheriting() { // expect left: unused function 'makeInheriting()'
    _ = Inheriting(count: 1)
}

// An accessor: only the left build compiles the getter's code that calls the helper.
public var rightReadValue: Int { // expect left: unused global variable 'rightReadValue'
    #if LEFT
    leftGetterHelper()
    #else
    0
    #endif
}

func leftGetterHelper() -> Int { // expect left: unused function 'leftGetterHelper()' // expect right: undecided function 'leftGetterHelper()'
    1
}

// A deinitializer: only the left build compiles its code that calls the helper.
public final class RightOwned { // expect left: unused class 'RightOwned'
    public init() {}

    deinit {
        #if LEFT
        leftCleanup()
        #endif
    }
}

func leftCleanup() {} // expect left: unused function 'leftCleanup()' // expect right: undecided function 'leftCleanup()'

// A property wrapper's `wrappedValue`, which each build declares apart.
@propertyWrapper
struct Wrapped { // expect left: unused struct 'Wrapped'
    #if LEFT
    var wrappedValue: Int { 1 }
    #else
    var wrappedValue: Int { 2 }
    #endif
}

public struct UsesWrapper { // expect left: unused struct 'UsesWrapper'
    @Wrapped var value: Int

    public init() {}

    public func read() -> Int {
        value
    }
}

// Synthesized decoding: the left build's key for a property only its code reads.
public struct Decoded: Decodable { // expect left: undecided struct 'Decoded'
    let common: Int
    #if LEFT
    let leftOnly: Int
    #endif

    enum CodingKeys: String, CodingKey {
        case common
        #if LEFT
        case leftOnly
        #endif
    }
}

public func rightReaderOfDecoded(_ decoded: Decoded?) -> Int { // expect left: unused function 'rightReaderOfDecoded(_:)'
    #if LEFT
    decoded?.leftOnly ?? 0
    #else
    decoded?.common ?? 0
    #endif
}

// A chain that crosses builds twice: the right build's tool calls the start, the left build's code the middle, the
// right build's code the end.
public func chainStart() -> Int { // expect left: unused function 'chainStart()'
    #if LEFT
    chainMiddle()
    #else
    0
    #endif
}

func chainMiddle() -> Int { // expect left: unused function 'chainMiddle()' // expect right: undecided function 'chainMiddle()'
    #if RIGHT
    chainEnd()
    #else
    0
    #endif
}

func chainEnd() -> Int { // expect left: undecided function 'chainEnd()' // expect right: undecided function 'chainEnd()'
    1
}

// Code no build compiles calls it, in a file only the right build compiles; only the left build compiles the code that
// calls the helper.
public func undecidedOnTheRight() -> Int { // expect left: unused function 'undecidedOnTheRight()' // expect right: undecided function 'undecidedOnTheRight()' // expect combined: undecided function 'undecidedOnTheRight()'
    #if LEFT
    helperOfUndecided()
    #else
    0
    #endif
}

func helperOfUndecided() -> Int { // expect left: unused function 'helperOfUndecided()' // expect right: undecided function 'helperOfUndecided()' // expect combined: undecided function 'helperOfUndecided()'
    1
}

// An override can go, leaving its base's to run: only the left build calls the base, and only the right build's tool
// names the subclass.
open class Runner {
    public init() {}

    open func run() -> Int { // expect left: redundant-public open instance method 'run()' // expect right: unused instance method 'run()' // expect combined: redundant-public open instance method 'run()'
        0
    }
}

public final class FastRunner: Runner { // expect left: unused class 'FastRunner'
    override public func run() -> Int { // expect right: unused instance method 'run()' // expect combined: unused instance method 'run()'
        1
    }
}

public func running(_ runner: Runner) -> Int { // expect right: unused function 'running(_:)'
    runner.run()
}

// Unused in both builds, one of each kind the report lists, for the deletion the combined report allows.
public enum Mode {
    case on
    case off // expect: unused enum case 'off'
}

public struct Settings {
    var unusedSetting = 0 // expect: unused instance property 'unusedSetting'

    static let unusedDefault = 1 // expect: unused static property 'unusedDefault'

    public init() {}

    init(label: Int) { // expect: unused initializer 'init(label:)'
        _ = label
    }

    subscript(index: Int) -> Int { // expect: unused subscript 'subscript(_:)'
        index
    }

    public func mode() -> Mode {
        .on
    }

    static func unusedFactory() -> Settings { // expect: unused static method 'unusedFactory()'
        Settings()
    }
}

public class Tally {
    public init() {}

    class func unusedTally() -> Int { // expect: unused class method 'unusedTally()'
        0
    }
}

let unusedGlobal = 2 // expect: unused global variable 'unusedGlobal'

actor UnusedActor {} // expect: unused actor 'UnusedActor'


typealias UnusedAlias = Settings // expect: unused typealias 'UnusedAlias'

protocol Unconformed {} // expect: unused protocol 'Unconformed'

extension Settings: Unconformed {}

final class UnusedOwner { // expect: unused class 'UnusedOwner'
    deinit {
        leftCleanup()
    }
}

enum UnusedKind { // expect: unused enum 'UnusedKind'
    case only
}
