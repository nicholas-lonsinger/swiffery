import Atlas
import AtlasMaking
import AtlasNaming

// `Course` names `Path`; the type is spelled `Course`.
// swiffery:ignore - declares a property of a type inferred through a typealias of a typealias
struct Circuit {
    let course = makeCourse()
}
