import LedgerC
import LedgerOutliers
import LedgerProtocols

// A C struct's conformance, which the store names the struct of by its Clang USR.
// swiffery:ignore - uses a conformance in a public typealias
public typealias MarkShelf = Shelf<Mark>
