import Foundation
import CatalogFoundation // expect: unused-import import of 'CatalogFoundation'

// swiffery:ignore - names `Foundation`'s symbols, which the file imports itself
func coveredReexport() -> Date {
    Date()
}
