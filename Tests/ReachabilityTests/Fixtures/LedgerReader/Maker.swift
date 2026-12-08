import Ledger

// `NotWitnessUnconstrained` declares the conformance this method witnesses.
// swiffery:ignore - witnesses a requirement for a conformance another file declares
struct Maker {
    func make() -> Entry {
        Entry()
    }
}
