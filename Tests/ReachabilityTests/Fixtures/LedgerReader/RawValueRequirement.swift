import Dependency
import Ledger
import LedgerMaking

// `Keyed`, of a package the scan does not read, requires its argument's `RawValue`, the raw type `Serial`, to be
// `Hashable`, which an extension in `Serial`'s own module declares.
// swiffery:ignore - uses a conformance of a type witness in a public function's type
public func keyShelfmarks(_ keys: Keyed<Shelfmark>) {}
