import ArgumentParser
import IndexStore

struct FileDump: AsyncParsableCommand {
  static let configuration = CommandConfiguration(
    commandName: "file",
    abstract: "Every occurrence in the non-system records of files whose path ends with a suffix, in source order."
  )

  @OptionGroup var options: StoreOptions

  @Argument(help: "The end of the source file's path.")
  var suffix: String

  @Option(help: "Only occurrences on this line.")
  var line: Int?

  func run() async throws {
    let loaded = try await options.open()
    for recordName in loaded.recordNames(user: true) {
      let reference = loaded.records[recordName]!
      guard reference.filePaths.contains(where: { $0.hasSuffix(suffix) }) else { continue }
      print("record \(recordName) [\(reference.modules.sorted().joined(separator: ","))]")
      let record = try loaded.store.record(named: recordName)
      var lines: [(Int, Int, String)] = []
      record.occurrences.forEach { occurrence in
        let position = occurrence.position
        if let line, position.line != line { return .continue }
        let info = SymbolInfo(occurrence.symbol)
        var text = "\(position.line):\(position.column)\t\(Roles.describe(occurrence.roles.rawValue))\t"
          + "\(info.kindDescription)\t\(info.propertiesDescription)\t\(info.name)\t\(info.usr)"
        occurrence.relations.forEach { relation in
          text += "\n      \(Roles.describe(relation.roles.rawValue))\t\(relation.symbol.name.string)\t\(relation.symbol.usr.string)"
          return .continue
        }
        lines.append((position.line, position.column, text))
        return .continue
      }
      for (_, _, text) in lines.sorted(by: { ($0.0, $0.1, $0.2) < ($1.0, $1.1, $1.2) }) { print("  \(text)") }
    }
  }
}
