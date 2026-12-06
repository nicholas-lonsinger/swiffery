// The scan knows only whether `DEBUG` is set. `compiler(>=6)` holds and `os(FreeBSD)` does not in both builds, and no
// build sets `NEVER_SET`, but to the scan each may or may not hold.

func debugClause() {
    #if DEBUG
    usedInDebug()
    #endif
}

func usedInDebug() {} // expect debug: tests-or-debug function 'usedInDebug()' // expect release: undecided function 'usedInDebug()'

func notDebugClause() {
    #if !DEBUG
    usedUnlessDebug()
    #endif
}

func usedUnlessDebug() {} // expect debug: undecided function 'usedUnlessDebug()'

func debugAndClause() {
    #if DEBUG && compiler(>=6)
    usedInDebugAnd()
    #endif
}

func usedInDebugAnd() {} // expect debug: tests-or-debug function 'usedInDebugAnd()' // expect release: undecided function 'usedInDebugAnd()'

func debugOrClause() {
    #if DEBUG || NEVER_SET
    usedInDebugOr()
    #endif
}

func usedInDebugOr() {} // expect release: undecided function 'usedInDebugOr()'

func notDebugOrClause() {
    #if !(DEBUG || NEVER_SET)
    usedInNeitherDebugNorFlag()
    #endif
}

func usedInNeitherDebugNorFlag() {} // expect debug: undecided function 'usedInNeitherDebugNorFlag()'

func elseifDebugAfterAnotherOS() {
    #if os(FreeBSD)
    usedOnAnotherOS()
    #elseif DEBUG
    usedInElseifDebug()
    #endif
}

func usedOnAnotherOS() { // expect: undecided function 'usedOnAnotherOS()'
    helperOfUsedOnAnotherOS()
}

// Only what code no build here compiles names uses it.
func helperOfUsedOnAnotherOS() {} // expect: undecided function 'helperOfUsedOnAnotherOS()'

func usedInElseifDebug() {} // expect debug: tests-or-debug function 'usedInElseifDebug()' // expect release: undecided function 'usedInElseifDebug()'

func debugAndElse() {
    #if DEBUG
    usedInDebugBranch()
    #else
    usedInReleaseBranch()
    #endif
}

func usedInDebugBranch() {} // expect debug: tests-or-debug function 'usedInDebugBranch()' // expect release: undecided function 'usedInDebugBranch()'

func usedInReleaseBranch() {} // expect debug: undecided function 'usedInReleaseBranch()'

func notDebugAndElse() {
    #if !DEBUG
    usedInNotDebugBranch()
    #else
    usedInElseOfNotDebug()
    #endif
}

func usedInNotDebugBranch() {} // expect debug: undecided function 'usedInNotDebugBranch()'

func usedInElseOfNotDebug() {} // expect debug: tests-or-debug function 'usedInElseOfNotDebug()' // expect release: undecided function 'usedInElseOfNotDebug()'

func elseifAfterDebug() {
    #if DEBUG
    print("debug")
    #elseif compiler(>=6)
    usedInElseifAfterDebug()
    #endif
}

func usedInElseifAfterDebug() {} // expect debug: undecided function 'usedInElseifAfterDebug()'

func elseifAfterNotDebug() {
    #if !DEBUG
    print("release")
    #elseif compiler(>=6)
    usedInElseifAfterNotDebug()
    #endif
}

func usedInElseifAfterNotDebug() {} // expect debug: tests-or-debug function 'usedInElseifAfterNotDebug()' // expect release: undecided function 'usedInElseifAfterNotDebug()'

func debugInsideAnotherClause() {
    #if compiler(>=6)
    #if DEBUG
    usedInNestedDebug()
    #endif
    #endif
}

func usedInNestedDebug() {} // expect debug: tests-or-debug function 'usedInNestedDebug()' // expect release: undecided function 'usedInNestedDebug()'

func clausesInsideDebug() {
    #if DEBUG
    #if compiler(>=6)
    usedInsideDebug()
    #else
    usedInElseInsideDebug()
    #endif
    #endif
}

func usedInsideDebug() {} // expect debug: tests-or-debug function 'usedInsideDebug()' // expect release: undecided function 'usedInsideDebug()'

func usedInElseInsideDebug() {} // expect: undecided function 'usedInElseInsideDebug()'

func bothBranches() {
    #if DEBUG
    calledFromBothBranches()
    #else
    calledFromBothBranches()
    #endif
}

// The debug branch uses it, and a build without `DEBUG` may use it too, from code the debug build did not compile.
func calledFromBothBranches() {} // expect debug: undecided function 'calledFromBothBranches()'

func debugCodeCaller() {
    #if DEBUG
    debugOnlyCaller()
    #endif
}

func usedByDebugOnlyDeclaration() {} // expect debug: tests-or-debug function 'usedByDebugOnlyDeclaration()' // expect release: undecided function 'usedByDebugOnlyDeclaration()'

func debugTopLevelOnly() -> Int { // expect debug: tests-or-debug function 'debugTopLevelOnly()' // expect release: undecided function 'debugTopLevelOnly()'
    1
}

func usedOnlyByTests() {} // expect: tests-or-debug function 'usedOnlyByTests()'

// Tests use it, and only tests' code this build did not compile names it.
func usedOnlyByTestsAndNamedInTests() {} // expect: tests-or-debug function 'usedOnlyByTestsAndNamedInTests()'

// Code no build here compiles makes one, indexes it and adds two.
struct Gadget { // expect: undecided struct 'Gadget'
    init(size: Int) {}

    subscript(index: Int) -> Int {
        index
    }

    static func + (lhs: Gadget, rhs: Gadget) -> Gadget {
        lhs
    }
}

#if os(FreeBSD)
typealias Destination = AlternateDestination
#else
typealias Destination = MainDestination
#endif

struct MainDestination {
    func write() {}
}

// What `Destination` stands for in code no build here compiles, so the compiled code may call its members.
struct AlternateDestination { // expect: undecided struct 'AlternateDestination'
    func write() {}
}

func writeToDestination() {
    Destination().write()
}

// Code no build here compiles declares another of its name, and names it nowhere else.
func declaredAgainOnAnotherOS() {} // expect: unused function 'declaredAgainOnAnotherOS()'

func overloadCaller() {
    #if compiler(>=6)
    pickOverload(1)
    #endif
}

func pickOverload(_ value: Int) {} // expect: parameter 'value' of 'pickOverload(_:)'

// A compiled clause names it, and uses the other overload.
func pickOverload(_ value: String) {} // expect: unused function 'pickOverload(_:)'

// Nothing names it, in any clause.
func usedNowhere() {} // expect: unused function 'usedNowhere()'

#if DEBUG
// A build without `DEBUG` does not compile these, so none is listed as used only by tests or debug-only code.
func debugOnlyCaller() {
    usedByDebugOnlyDeclaration()
}

func debugOnlyUsedByTests() {}

func debugOnlyUsedNowhere() {} // expect debug: unused function 'debugOnlyUsedNowhere()'

func debugOnlyNamedOnAnotherOS() {} // expect debug: undecided function 'debugOnlyNamedOnAnotherOS()'
#endif

#if DEBUG || NEVER_SET
// A build without `DEBUG` may compile it.
func maybeShipping() {} // expect debug: tests-or-debug function 'maybeShipping()'
#endif

#if os(FreeBSD)
// No build here compiles these, so neither store holds them.
func onAnotherOSOnly() -> Int {
    debugOnlyNamedOnAnotherOS()
    return (Gadget(size: 1) + Gadget(size: 2))[0]
}

func declaredAgainOnAnotherOS() {}
#endif
