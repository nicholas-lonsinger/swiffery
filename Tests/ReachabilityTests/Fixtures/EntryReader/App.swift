import Catalog
import CatalogExtras

// The `main()` the compiler calls is the one `CatalogExtras` adds to `Entry`, which the store records no use of.
@main // expect: unjudged @main type 'App', whose 'main()' the store does not show the declarer of
struct App: Entry {
    init() {}
}
