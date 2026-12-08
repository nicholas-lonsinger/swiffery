import Distributed

// Nothing alive takes the module's: each actor in a type takes the type's, `Named` fixes its own, and `Idle` is unused.
typealias DefaultDistributedActorSystem = LocalTestingDistributedActorSystem // expect: unused typealias 'DefaultDistributedActorSystem'

distributed actor Named {
    typealias ActorSystem = LocalTestingDistributedActorSystem

    distributed func ping() -> Int {
        1
    }
}

distributed actor Idle {} // expect: unused actor 'Idle'

enum Stage {
    typealias DefaultDistributedActorSystem = LocalTestingDistributedActorSystem

    distributed actor Nested {
        distributed func ping() -> Int {
            1
        }
    }
}

enum Scene {
    typealias DefaultDistributedActorSystem = LocalTestingDistributedActorSystem

    static func ping() async throws -> Int {
        distributed actor Local {
            distributed func ping() -> Int {
                1
            }
        }
        return try await Local(actorSystem: LocalTestingDistributedActorSystem()).ping()
    }
}

let system = LocalTestingDistributedActorSystem()
print(try await Named(actorSystem: system).ping())
print(try await Stage.Nested(actorSystem: system).ping())
print(try await Scene.ping())
