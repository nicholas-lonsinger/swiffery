import Ledger
import LedgerMaking
import LedgerProtocols

// `Gathering` requires its `Gathered`'s `Element`, `Ream`, to be a `Sequence`: the file that declares the conformance
// uses the conformance of a type witness of its own type witness.
// swiffery:ignore - declares a conformance whose type witness's type witness a requirement constrains
struct Gatherer: Gathering {
    typealias Gathered = Reams
}
