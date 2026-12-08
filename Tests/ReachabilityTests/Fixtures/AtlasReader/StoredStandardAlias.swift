import AtlasMaking
import AtlasNaming

// `Count` names `Swift.Int`, whose module no file imports, and needs `AtlasNaming` all the same.
// swiffery:ignore - declares a property of a type inferred through a typealias of a standard library type
struct Tally {
    let count = makeCount()
}
