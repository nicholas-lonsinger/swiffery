import CatalogActors
import Distributed

public func makeGreeter() -> Greeter {
    Greeter(actorSystem: LocalTestingDistributedActorSystem())
}
