// Only tests depend on it in the left build, so it is test code there; a program depends on it in the right build.

public func aid() {} // expect left: unused function 'aid()'

public func helper() {} // expect right: unused function 'helper()' // expect combined: tests-or-debug function 'helper()'

// The left build's tests and the right build's tool call it; only the left build compiles its code that calls the helper,
// which the left build does not ship.
public func sharedAid() {
    #if LEFT
    aidOnTheLeft()
    #endif
}

func aidOnTheLeft() {} // expect right: undecided function 'aidOnTheLeft()' // expect combined: tests-or-debug function 'aidOnTheLeft()'
