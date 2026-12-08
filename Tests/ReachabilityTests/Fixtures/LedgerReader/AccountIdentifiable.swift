import Ledger

// `Identifiable` requires its `ID`, `Serial`, to be `Hashable`, which an extension in `Serial`'s own module declares.
// swiffery:ignore - declares a conformance whose type witness another file's witness infers
extension Account: Identifiable {}
