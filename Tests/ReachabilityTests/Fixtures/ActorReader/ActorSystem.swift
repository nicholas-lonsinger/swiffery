import CatalogActors
import CatalogStage

// The store records nothing where the code names the actor system the compiler synthesizes for `CatalogActors`'s
// distributed actor.
// swiffery:ignore - names a synthesized member of `CatalogActors`'s type only
func actorSystem() -> String {
    "\(type(of: makeGreeter().actorSystem))"
}
