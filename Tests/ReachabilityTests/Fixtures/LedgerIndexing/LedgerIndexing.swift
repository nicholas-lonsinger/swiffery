import Ledger
import LedgerProtocols

// A protocol and a conformance to it of another module's type, which the mangled name of a declaration using it does
// not name, as it names no conformance declared in its protocol's module; a conformance of `Array`, which a type
// written in sugar names where the store records no reference; and one of `Tray`, conditional on a type witness of its
// argument's.

public protocol Indexed {}

extension Stamp: Indexed {}

extension Array: @retroactive Labeled where Element: Labeled {}

extension Tray: @retroactive Labeled where Item: Holding, Item.Held: Labeled {}
