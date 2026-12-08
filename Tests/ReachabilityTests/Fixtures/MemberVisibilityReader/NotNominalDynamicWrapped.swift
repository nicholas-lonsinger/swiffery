import AlmanacConformances
import AlmanacExtras
import Catalog

// `season` is a `Lens<Season>`, not the `Season` its declaration writes, and its `hashValue` is the one
// `AlmanacConformances` synthesizes, which the file names nothing else of.
// swiffery:ignore - reads a member the compiler synthesizes on what a dynamic member subscript returns
func wrappedSeasonHash() -> Int {
    seasonHolderLens().season.hashValue // expect: unjudged member 'hashValue' of a value whose type is not written, until the type is written
}
