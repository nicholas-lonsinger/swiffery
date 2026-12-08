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
    _ = ((nil as ValueWithA?)?.value, (nil as ValueWithoutA?)?.value, (nil as DecodedWithA?)?.value)
    return takesConfigured("")
}
#endif

// One compilation writes the property with an initial value and the other without, which needs the class's
// initializer, though nothing calls it.
final class ValueWithA {
    #if TWICE_A
    var value = 0
    #else
    let value: Int
    #endif

    init(start: Int) {
        value = start
    }
}

final class ValueWithoutA {
    #if TWICE_A
    let value: Int
    #else
    var value = 0
    #endif

    init(start: Int) {
        value = start
    }
}

// Only the compilation with `TWICE_A` has the compiler write `init(from:)` for the class.
#if TWICE_A
protocol TwiceModel: Decodable {}
#else
protocol TwiceModel {}
#endif

final class DecodedWithA: TwiceModel {
    let value: Int

    init(value: Int) {
        self.value = value
    }
}
