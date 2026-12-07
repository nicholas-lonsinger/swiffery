// Overrides each build needs to compile, on a type only the other build's code uses.

// An override that is also a witness: the left build calls the requirement and the base, and only the right build's
// tool names the subclass. The base's `make()` returns the base, which does not satisfy `-> Self` for the subclass.
public protocol Maker {
    func make() -> Self // expect right: unused instance method 'make()'
}

public func makeAny(_ maker: (any Maker)?) { // expect right: unused function 'makeAny(_:)'
    _ = maker?.make()
}

open class MakerBase {
    public init() {}

    open func make() -> MakerBase { // expect right: unused instance method 'make()'
        MakerBase()
    }
}

public final class MadeSub: MakerBase, Maker { // expect left: unused class 'MadeSub'
    override public func make() -> MadeSub { // expect right: unused instance method 'make()'
        MadeSub()
    }
}

// An override needs the member it overrides, which each build declares apart: only the left build's tool calls the
// override.
class SplitBase { // expect right: unused class 'SplitBase'
    #if LEFT
    func split() -> Int {
        1
    }
    #else
    func split() -> Int {
        2
    }
    #endif
}

final class SplitSub: SplitBase { // expect right: unused class 'SplitSub'
    override func split() -> Int {
        3
    }
}

public func splitting() -> Int { // expect right: unused function 'splitting()'
    SplitSub().split()
}

// A subclass inherits its superclass's convenience initializers only while it overrides each designated one: the left
// build calls the inherited one, and only the right build calls the superclass's other designated initializer.
open class ConvenienceBase {
    public init() {} // expect right: unused initializer 'init()' // expect left: redundant-public public initializer 'init()' // expect combined: redundant-public public initializer 'init()'

    public init(count: Int) { // expect left: unused initializer 'init(count:)'
        _ = count
    }

    public convenience init(label: String) { // expect right: unused initializer 'init(label:)'
        _ = label
        self.init()
    }
}

public final class InheritsConvenience: ConvenienceBase { // expect right: unused class 'InheritsConvenience'
    let stored: Int

    override public init() { // expect left: redundant-public public initializer 'init()' // expect combined: redundant-public public initializer 'init()'
        stored = 0
        super.init()
    }

    override public init(count: Int) { // expect left: unused initializer 'init(count:)'
        stored = count
        super.init(count: count)
    }
}

// Two initializers a subclass inherits, which the compiler writes at one place: both builds construct the subclass with
// one, and only the left build compiles a call of the other, in a function only the right build's tool calls.
open class InheritedPair {
    public init() {}

    public init(count: Int) { // expect left: unused initializer 'init(count:)' // expect right: undecided initializer 'init(count:)' // expect combined: redundant-public public initializer 'init(count:)'
        _ = count
    }
}

public final class InheritsPair: InheritedPair {}

public func constructsInheritedPair() { // expect left: unused function 'constructsInheritedPair()'
    #if LEFT
    _ = InheritsPair(count: 1)
    #endif
}
