import CatalogExtras
#if NEVER_SET
import CatalogNesting
#endif

// swiffery:ignore - uses `CatalogExtras` only in code this build does not compile
func inactive() {
    #if NEVER_SET
    _ = Book.Format.paper.summary()
    #endif
}
