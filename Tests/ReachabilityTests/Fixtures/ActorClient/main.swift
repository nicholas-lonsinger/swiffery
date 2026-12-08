import ActorStage
import ActorSystemAlias
import Distributed

// The actor takes the `DefaultDistributedActorSystem` of the module the file imports, which `ActorStage` loads too.
distributed actor Client {
    distributed func ping() -> Int {
        1
    }
}

print(stageVersion, try await Client(actorSystem: LocalTestingDistributedActorSystem()).ping())
