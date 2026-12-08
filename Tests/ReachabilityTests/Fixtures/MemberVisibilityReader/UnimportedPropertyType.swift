import AtlasMaking
import Catalog // expect: unused-import import of 'Catalog'

// With MemberImportVisibility, a struct's property needs no import of its type's module, which the file does not
// import.
// swiffery:ignore - declares a property of an inferred type of a module the file does not import
struct Errand {
    let route = makeRoute()
}
