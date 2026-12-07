import Catalog
import CatalogExtras

// The declarations the files `NotTuple*.swift` read `rawValue` on, a member of `Catalog`'s `Genre` the store does not
// record, where a tuple with a `rawValue` element is in sight: each of those files needs its import of `Catalog`.
typealias GenreAlias = Genre

enum Shelving { // expect: unused enum 'Shelving'
    typealias GenreAlias = (rawValue: String, count: Int)
}

func shelvedGenre() -> (rawValue: Int, count: Int) { // expect: unused function 'shelvedGenre()'
    (1, 1)
}

func shelvedGenre() -> Genre {
    favoriteGenre()
}

@propertyWrapper
struct Projecting<Value> {
    var wrappedValue: Value

    var projectedValue: Genre {
        favoriteGenre()
    }
}

struct ProjectingHolder {
    @Projecting var pair: (rawValue: String, count: Int) = ("a", 1)
}
