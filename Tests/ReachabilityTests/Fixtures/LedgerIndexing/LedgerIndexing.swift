import Ledger
import LedgerProtocols

// A protocol and a conformance to it of another module's type, which the mangled name of a declaration using it does
// not name, as it names no conformance declared in its protocol's module; and a conformance of `Array`, which a type
// written in sugar names where the store records no reference.

public protocol Indexed {}

extension Stamp: Indexed {}

extension Array: @retroactive Labeled where Element: Labeled {}
