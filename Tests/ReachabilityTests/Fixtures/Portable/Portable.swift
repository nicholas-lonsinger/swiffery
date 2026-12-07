// Compiled by two builds, one setting `LEFT` and one `RIGHT`, as two platforms compile one library; each line's
// `combined` markers are what the two scans' verdicts show together.

// Used by a module only the left build compiles.
public func usedOnTheLeft() {} // expect right: unused function 'usedOnTheLeft()'

public func unusedOnBoth() {} // expect: unused function 'unusedOnBoth()'

#if LEFT
public func declaredOnTheLeftOnly() {} // expect left: unused function 'declaredOnTheLeftOnly()' // expect combined: unused function 'declaredOnTheLeftOnly()'
#endif

// The right build compiles the code that calls it.
public func calledOnTheRight() {} // expect left: undecided function 'calledOnTheRight()'

// The right build compiles the code that names it, which uses a local of its name.
public func namedOnTheRight() {} // expect left: undecided function 'namedOnTheRight()' // expect right: unused function 'namedOnTheRight()' // expect combined: unused function 'namedOnTheRight()'

// No build compiles the code that calls it.
public func namedByNeither() {} // expect: undecided function 'namedByNeither()'

// Tests only the left build compiles call it, and code that may ship, which only the right build compiles, names it.
public func testedOnTheLeft() {} // expect left: undecided function 'testedOnTheLeft()' // expect right: unused function 'testedOnTheLeft()' // expect combined: tests-or-debug function 'testedOnTheLeft()'

// Tests only the left build compiles call it, and debug-only code no build compiles names it.
public func testedOnTheLeftNamedInDebugCode() {} // expect left: tests-or-debug function 'testedOnTheLeftNamedInDebugCode()' // expect right: undecided function 'testedOnTheLeftNamedInDebugCode()' // expect combined: tests-or-debug function 'testedOnTheLeftNamedInDebugCode()'

public struct UnusedOnBothType { // expect: unused struct 'UnusedOnBothType'
    public func member() {}
}

public struct UsedOnTheLeftType { // expect right: unused struct 'UsedOnTheLeftType'
    public init() {}

    public func unusedMember() {} // expect left: unused instance method 'unusedMember()' // expect combined: unused instance method 'unusedMember()'
}

// The left build's tool also takes it as a value, which fixes its signature there.
public func takes(_ value: Int, unread: Int) -> Int { value } // expect right: parameter 'unread' of 'takes(_:unread:)'

public func ignoredAndUsedOnTheLeft() {} // swiffery:ignore - the left build's tool calls it // expect left: superfluous-ignore // expect combined: superfluous-ignore

public func usedOnBothAndIgnored() {} // swiffery:ignore - both builds' tool calls it // expect: superfluous-ignore

// Declared once in each build; a tool only the right build compiles uses it.
#if LEFT
public struct Twin {} // expect left: unused struct 'Twin' // expect combined: unused struct 'Twin'
#else
public struct Twin {}
#endif

// A member of each build's type: listed with it on the left, and on its own on the right, where the type is used.
extension Twin {
    public func unusedInEitherTwin() {} // expect right: unused instance method 'unusedInEitherTwin()' // expect combined: unused instance method 'unusedInEitherTwin()'
}

// A tool both builds compile calls it on the right, and a function of its own on the left.
#if RIGHT
public func platformHelper() -> Int {
    1
}
#endif
