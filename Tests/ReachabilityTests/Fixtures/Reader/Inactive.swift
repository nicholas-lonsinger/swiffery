import CatalogExtras
#if NEVER_SET
import CatalogNesting // swiffery:ignore - for code this build does not compile
#endif

// swiffery:ignore - uses `CatalogExtras` only in code this build does not compile
func inactive() {
    #if NEVER_SET // expect: unjudged clause no compilation compiled, until a build that compiles it is combined
    _ = Book.Format.paper.summary()
    #endif
}
