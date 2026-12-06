import Catalog // expect: unused-import import of 'Catalog'
import CatalogExports // expect: unused-import import of 'CatalogExports'
@testable import CatalogExtras // expect: unused-import import of 'CatalogExtras'
import Foundation

// swiffery:ignore - names nothing of a first-party module
func formatted() -> String {
    String(describing: Date())
}
