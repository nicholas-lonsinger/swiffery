import Catalog

// The store records nothing of a local type, whose `hashValue` the compiler synthesizes.
// swiffery:ignore - reads a member the compiler synthesizes for a local type
func localHash() -> Int {
    struct Local: Hashable {
        func hash() -> Int {
            hashValue // expect: unjudged member 'hashValue' named unqualified in a type the store shows no one struct, class, enum or actor at
        }
    }
    return Local().hash() // expect: unjudged member 'hash' of a value named where the store records nothing
}
