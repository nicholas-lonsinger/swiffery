import LedgerConformances
import LedgerProtocols

// `Float64`, a typealias of the standard library, names `Double`, whose conformance `LedgerConformances` declares.
// swiffery:ignore - uses a conformance in a public typealias
public typealias NumberShelf = Shelf<Float64>
