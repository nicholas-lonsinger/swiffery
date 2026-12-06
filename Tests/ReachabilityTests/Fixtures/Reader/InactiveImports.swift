#if NEVER_SET
import CatalogExports
#else
import Foundation
#endif
import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - names nothing of a first-party module
func onlyImportsInactive() -> Date {
    Date()
}
