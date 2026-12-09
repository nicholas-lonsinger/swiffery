import CatalogExtras // expect: undecided-import import of 'CatalogExtras'
#if NEVER_SET
import CatalogNesting // swiffery:ignore - for code this build does not compile
#endif

// swiffery:ignore - uses `CatalogExtras` only in code this build does not compile
func inactive() {
    #if NEVER_SET
    _ = Book.Format.paper.summary()
    #endif
}
