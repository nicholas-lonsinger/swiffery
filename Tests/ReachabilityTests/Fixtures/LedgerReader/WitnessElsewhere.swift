import LedgerConformances
import LedgerMaking

// The type witness `Annotator`'s witness infers, in another file, uses a conformance: this file, which declares the
// conformance, needs its module.
// swiffery:ignore - declares a conformance whose type witness another file's witness infers
extension Annotator: Labeling {}
