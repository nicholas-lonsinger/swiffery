@preconcurrency import Catalog
import CatalogExtras

// Sending a `Ledger` needs the `@preconcurrency` import in the Swift 6 language mode; the store records no use of
// `Catalog`.
// swiffery:ignore - sends a value of a type of a module built in the Swift 5 language mode
func sendLedger() async {
    let entry = ledger()
    Task.detached { keep(entry) }
    keep(entry)
}

func keep(_: Any) {}
