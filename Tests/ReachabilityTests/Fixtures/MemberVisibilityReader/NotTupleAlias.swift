import Catalog

// swiffery:ignore - reads a member of `Catalog`'s type through a typealias
func aliasRawValue(_ genre: GenreAlias) -> String {
    genre.rawValue
}
