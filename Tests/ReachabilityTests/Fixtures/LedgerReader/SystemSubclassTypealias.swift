import Foundation
import LedgerOutliers
import LedgerProtocols

// `NSNumber` inherits `NSObject`'s conformance, which the store does not show, as it holds no record of `Foundation`.
// swiffery:ignore - uses a conformance in a public typealias
public typealias BoxedNumberShelf = Shelf<NSNumber>
