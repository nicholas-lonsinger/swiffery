import Distributed

print(try await Remote(actorSystem: LocalTestingDistributedActorSystem()).ping())
