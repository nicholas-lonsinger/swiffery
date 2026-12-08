import Atlas
import AtlasMaking
import AtlasNaming // expect: unused-import import of 'AtlasNaming'

// No typealias `AtlasNaming` declares names `Chart`, so none can spell the first property's type; the second's is
// written.
// swiffery:ignore - declares properties of types no typealias of an imported module spells
struct Gazetteer {
    let chart = makeChart()
    let start: Route
}
