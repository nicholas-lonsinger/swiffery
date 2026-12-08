import TwinSupport

// Compiled into TwinA, into TwinB with `TWIN_B`, and into the tests TwinTests with `TWIN_TESTS`. A declaration here
// stays while one module's copy of it is used, and each module still compiles its own copy: what that copy's code needs
// is kept with the declaration.

// The tool uses TwinA's copy of `twinUsed()`, and no module a copy of `twinUnused()`.
public func twinUsed() -> Int {
    1
}

public func twinUnused() {} // expect: unused function 'twinUnused()'

// The tool calls TwinA's copy. TwinB's copy calls what only TwinB declares and a function here only it calls, which no
// other module names, and reads, through a subclass, the property of a class only TwinB declares, constructing neither;
// the tests' copy, what only tests call.
public func twinCaller() {
    #if TWIN_B
    onlyTwinBCallee(1)
    twinHelper()
    _ = (nil as TwinBStoring?)?.stored
    #endif
    #if TWIN_TESTS
    calledOnlyByTwinTests()
    #endif
}

public func twinHelper() {} // expect: redundant-public public function 'twinHelper()'

#if TWIN_B
class TwinBStoring: OnlyTwinBStorage {}
#endif

// Code the tool does not compile calls TwinA's copy.
public func twinMaybeCalled() { // expect: undecided function 'twinMaybeCalled()'
    #if TWIN_B
    onlyTwinBMaybeCallee()
    #endif
}

// Only the tests call their copy.
func twinTested() { // expect: tests-or-debug function 'twinTested()'
    #if TWIN_B
    onlyTwinBTestedCallee()
    #endif
}

// The tool calls TwinA's copy, which keeps TwinB's code and what it calls: the ignore keeps nothing more.
// swiffery:ignore - TwinB's copy is called by name at run time // expect: superfluous-ignore
public func twinIgnored() {
    #if TWIN_B
    onlyInTwinB()
    #endif
}

// The tool calls TwinA's copy; the parameter is reported once.
public func twinTakes(_ value: Int) -> Int { // expect: parameter 'value' of 'twinTakes(_:)'
    1
}
