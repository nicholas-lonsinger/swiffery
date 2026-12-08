// Members a type needs to compile that each build declares apart, on a type only the right build's tool uses.

// The attribute needs a dynamic member subscript, whether code reads a dynamic member or not.
@dynamicMemberLookup
public struct SplitLookup { // expect left: unused struct 'SplitLookup'
    public init() {}

    #if LEFT
    public subscript(dynamicMember member: String) -> Int {
        member.count
    }
    #else
    public subscript(dynamicMember member: String) -> Int {
        member.count + 1
    }
    #endif
}

// A class that stores a value its declaration writes none for needs a designated initializer; nothing constructs it.
public final class SplitStorage { // expect left: undecided class 'SplitStorage'
    let splitHeld: Int

    #if LEFT
    init(leftHeld: Int) {
        splitHeld = leftHeld
    }
    #else
    init(rightHeld: Int) {
        splitHeld = rightHeld
    }
    #endif
}

public func readSplitStorage(_ storage: SplitStorage?) -> Int { // expect left: unused function 'readSplitStorage(_:)'
    storage?.splitHeld ?? 0
}
