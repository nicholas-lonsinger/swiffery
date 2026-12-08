import Ledger
import LedgerProtocols

// Conformances of other modules' types, which a file that uses one where the compiler checks it must import this
// module for: for `LedgerReader`, whose files name nothing else of it.

extension Entry: @retroactive Labeled {}

extension Double: @retroactive Labeled {}
