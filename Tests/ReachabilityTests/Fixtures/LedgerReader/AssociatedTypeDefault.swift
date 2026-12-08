import LedgerConformances
import LedgerMaking

// A public conformance whose type witness is its protocol's default uses that default's conformance.
// swiffery:ignore - takes a type witness from a default
public struct Filing: Filed {}
