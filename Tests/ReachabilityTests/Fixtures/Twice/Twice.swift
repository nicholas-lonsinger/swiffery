// Both compilations of the module compile this file. Only the one without `TWICE_A` calls these functions, and only
// the one with it calls, from them, what only it declares. The two spell `Configured` as different types, so each
// compiles `takesConfigured(_:)` as a declaration of its own.
#if TWICE_A
typealias Configured = Int
#else
typealias Configured = String
#endif

func takesConfigured(_ value: Configured) -> Configured {
    #if TWICE_A
    onlyWithA()
    #endif
    return value
}

func takesNothingConfigured() {
    #if TWICE_A
    alsoOnlyWithA()
    #endif
}

#if TWICE_A
func onlyWithA() {}

func alsoOnlyWithA() {}
#else
// swiffery:ignore - called by name at run time
func callsWithoutA() -> String {
    takesNothingConfigured()
    return takesConfigured("")
}
#endif
