import Almanac
import AlmanacExtras

// The declarations the files `Nominal*.swift` read members the compiler synthesizes on.
func firstSeason() -> Season {
    .spring
}

func maybeSeason() -> Season? {
    .spring
}

let currentSeason: Season = .spring

let seasons: [Season] = [.spring]

struct SeasonHolder {
    let season: Season = .spring

    func nextSeason() -> Season {
        .spring
    }
}

func makeFolio() -> Folio {
    Folio()
}

func makeMark() -> Mark {
    Mark()
}

func makeTally() -> Tally<Int> {
    Tally()
}

func seasonLens() -> Lens<Season> {
    Lens(.spring)
}

func seasonHolderLens() -> Lens<SeasonHolder> {
    Lens(SeasonHolder())
}

typealias SeasonLens = Lens<Season>

func identity<Value>(_ value: Value) -> Value {
    value
}
