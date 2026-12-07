// Extensions, which the report does not list, kept alive by one build and needed to compile by another.

// Each build declares the extended type apart. Only the left build compiles the member that keeps the extension alive,
// and the right build compiles the extension's header, which names the right build's type.
#if LEFT
public struct SplitHolder {
    public init() {}
}
#else
public struct SplitHolder { // expect right: unused struct 'SplitHolder' // expect combined: redundant-public public struct 'SplitHolder'
    public init() {} // expect combined: unused initializer 'init()'
}
#endif

extension SplitHolder {
    #if LEFT
    public func leftOnly() -> Int {
        1
    }
    #endif

    func sharedByBoth() -> Int { // expect left: unused instance method 'sharedByBoth()' // expect combined: unused instance method 'sharedByBoth()'
        2
    }
}

// The extension is dead on the left and undecided on the right, where code no build compiles names its member: it
// stays undecided, and with it the left build's type its header names.
#if LEFT
public struct SplitShelf { // expect left: unused struct 'SplitShelf' // expect combined: undecided struct 'SplitShelf' // expect combined: redundant-public public struct 'SplitShelf'
    public init() {} // expect combined: unused initializer 'init()'
}
#else
public struct SplitShelf { // expect right: undecided struct 'SplitShelf' // expect combined: undecided struct 'SplitShelf'
    public init() {} // expect right: unused initializer 'init()' // expect combined: unused initializer 'init()'
}
#endif

extension SplitShelf {
    #if RIGHT
    func rightOnly() -> Int {
        1
    }
    #endif

    func onTheShelf() -> Int { // expect right: unused instance method 'onTheShelf()' // expect combined: unused instance method 'onTheShelf()'
        2
    }
}

#if NEITHER
func namesRightOnly() -> Int {
    rightOnly()
}
#endif

// An extension whose members are none makes a type conform, and another declaration of the type's name is unused.
public struct Holding { // expect right: unused struct 'Holding'
    public init() {}

    struct Comparing {} // expect left: unused struct 'Comparing' // expect combined: unused struct 'Comparing'
}

struct Comparing {} // expect right: unused struct 'Comparing'

extension Comparing: Equatable {}

public func compares() -> Bool { // expect right: unused function 'compares()'
    Comparing() == Comparing()
}
