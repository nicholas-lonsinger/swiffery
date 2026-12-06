import Observation

// A macro of a module the store compiled, as a package's is, can expand to declarations whose interfaces name anything.
@attached(member, names: named(_$observationRegistrar), named(access), named(withMutation), named(shouldNotifyObservers))
@attached(memberAttribute)
@attached(extension, conformances: Observable)
public macro Watched() = #externalMacro(module: "ObservationMacros", type: "ObservableMacro")
