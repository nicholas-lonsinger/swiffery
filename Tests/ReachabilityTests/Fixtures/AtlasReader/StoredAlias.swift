import Atlas
import AtlasMaking
import AtlasNaming

// `makePath()` returns `AtlasNaming`'s `Path`, so the property's type is spelled `Path`, which needs `AtlasNaming`.
// swiffery:ignore - declares a property of a type inferred through a typealias of another module
struct Trail {
    let path = makePath()
}
