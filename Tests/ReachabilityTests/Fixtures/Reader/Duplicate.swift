import CatalogExtras // expect: unused-import import of 'CatalogExtras'
import Foundation
import CatalogExtras // expect: unused-import import of 'CatalogExtras'

// swiffery:ignore - names nothing of a first-party module
func duplicated() -> Date {
    Date()
}
