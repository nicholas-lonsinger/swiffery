import Catalog
import CatalogExtras

// The `main()` the compiler calls is the one `CatalogExtras` adds to `Entry`, which the store records no use of.
@main
struct App: Entry {
    init() {}
}
