import Ledger // expect: unused-import import of 'Ledger'
import LedgerConformances
import LedgerProtocols

// The store records `Element` as a typealias the compiler inferred, which no record defines: a type witness of
// `OwnEntries`, which can be `Entry` but no type an extension in `Ledger` declares a conformance of.
// swiffery:ignore - uses a conformance of a type witness named in an inlined body
@inlinable public func labelOwnElement() {
    useLabeledType(OwnEntries.Element.self)
}
