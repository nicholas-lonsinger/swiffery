// Ignore directives judged by what the builds show together.

// The left build compiles the ignored debug-only extension, and judges the ignore superfluous: code it does not compile
// names the type either way. The right build compiles that code, and nothing calls it. Combined, without the ignore,
// the type is unused.
struct Registered {} // expect left: undecided struct 'Registered' // expect right: undecided struct 'Registered' // expect combined: tests-or-debug struct 'Registered'

#if RIGHT
func registersOnTheRight() { // expect right: unused function 'registersOnTheRight()' // expect combined: unused function 'registersOnTheRight()'
    _ = Registered()
}
#endif

#if DEBUG && LEFT
// swiffery:ignore - found by reflection in debug builds // expect left: superfluous-ignore
extension Registered: Sendable {}
#endif

// Each build needs the ignore for its own report; combined, the left build's code that the right build's tool runs
// calls what it covers.
// swiffery:ignore - called on the left // expect combined: superfluous-ignore
func ignoredAndCalledAcross() {}

public func callerOfIgnored() -> Int { // expect left: unused function 'callerOfIgnored()'
    #if LEFT
    ignoredAndCalledAcross()
    #endif
    return 0
}
