@_implementationOnly import Foundation
import CatalogFoundation

// The import of `Foundation` gives the public function's signature nothing; `CatalogFoundation`'s re-export does.
// swiffery:ignore - names `Foundation`'s symbols in a public signature
public func implementationOnlyCover() -> Date {
    Date()
}
