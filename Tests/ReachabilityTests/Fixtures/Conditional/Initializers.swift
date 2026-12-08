// A class whose first designated initializer only a build with `DEBUG` compiles: a build without it needs another for
// the property shipped code reads. Nothing constructs the class.
final class Configured {
    let level: Int

    #if DEBUG
    init(debugLevel: Int) {
        level = debugLevel
    }
    #endif

    init(level: Int) {
        self.level = level
    }
}

func configuredLevel() -> Int? {
    (nil as Configured?)?.level
}
