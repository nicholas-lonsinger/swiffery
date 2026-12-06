public func coreUsedByCommand() -> Int {
    1
}

// The command depends on this module and runs as a program, so what only its tests reach here is listed.
public func commandCoreOnlyTested() -> Int { // expect: tests-or-debug function 'commandCoreOnlyTested()'
    2
}

// Only the script's code this build did not compile imports this module and names it.
public func coreNamedOnAnotherOS() {} // expect: undecided function 'coreNamedOnAnotherOS()'
