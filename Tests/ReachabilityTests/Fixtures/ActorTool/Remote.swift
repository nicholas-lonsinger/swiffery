import Distributed

// A distributed actor that fixes no actor system of its own takes the `DefaultDistributedActorSystem` its scope sees:
// the right build's from another file of its module.
distributed actor Remote {
    #if LEFT
    typealias ActorSystem = LocalTestingDistributedActorSystem
    #endif

    distributed func ping() -> Int {
        1
    }
}
