import ArgumentParser

struct Units: AsyncParsableCommand {
  static let configuration = CommandConfiguration(
    abstract: "One tab-separated line per non-system unit."
  )

  @OptionGroup var options: StoreOptions

  func run() async throws {
    let loaded = try await options.open()
    let units = loaded.units.filter { !$0.isSystem }.sorted {
      ($0.moduleName, $0.mainFile, $0.outputFile, $0.name) < ($1.moduleName, $1.mainFile, $1.outputFile, $1.name)
    }
    print(["module", "main-file", "output-file", "working-directory", "triple", "is-system", "records", "units", "files", "unit"]
      .joined(separator: "\t"))
    for unit in units {
      print(
        [
          unit.moduleName, unit.mainFile, unit.outputFile, unit.workingDirectory, unit.target, String(unit.isSystem),
          String(unit.count(of: .record)), String(unit.count(of: .unit)), String(unit.count(of: .file)), unit.name,
        ].joined(separator: "\t")
      )
    }
  }
}
