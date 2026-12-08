import Foundation
import Ledger
import LedgerC
import LedgerProtocols

// Conformances of types the store names otherwise than a mangled name does, a C struct and a type whose name is not
// ASCII, and of classes their subclasses inherit, for `LedgerReader`, whose files name nothing else of this module.

extension Mark: @retroactive Labeled {}

extension Café: @retroactive Labeled {}

extension Page: @retroactive Labeled {}

extension NSObject: @retroactive Labeled {}
