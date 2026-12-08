import Ledger

// `WitnessElsewhere` declares the conformance this witness's type is a type witness of.
// swiffery:ignore - witnesses a requirement for a conformance another file declares
struct Annotator {
    func label() -> Entry {
        Entry()
    }
}
