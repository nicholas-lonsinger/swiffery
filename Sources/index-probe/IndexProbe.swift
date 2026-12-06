import ArgumentParser

@main
struct IndexProbe: AsyncParsableCommand {
  static let configuration = CommandConfiguration(
    commandName: "index-probe",
    abstract: "Print what a Swift index store holds.",
    subcommands: [Summary.self, SymbolSearch.self, Units.self, FileDump.self, Sweep.self]
  )
}

struct StoreOptions: ParsableArguments {
  @Argument(help: "The index store: the directory that holds `v5`.")
  var store: String

  @Option(help: "The libIndexStore to read it with. Defaults to the one beside the toolchain's swiftc.")
  var library: String?

  func open() async throws -> LoadedStore {
    try await LoadedStore.open(path: store, library: library)
  }
}
