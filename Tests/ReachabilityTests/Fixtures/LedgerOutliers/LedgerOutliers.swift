import Dependency
import Foundation
import Ledger
import LedgerC
import LedgerProtocols

// Conformances of types the store names otherwise than a mangled name does, a C struct and a type whose name is not
// ASCII, of classes their subclasses inherit, and of a type a conformance the scan does not read takes as a type
// witness, for `LedgerReader`, whose files name nothing else of this module.

extension Mark: @retroactive Labeled {}

extension Café: @retroactive Labeled {}

extension Page: @retroactive Labeled {}

extension NSObject: @retroactive Labeled {}

extension Character: @retroactive Describing {
    public func describe() -> String {
        String(self)
    }
}
