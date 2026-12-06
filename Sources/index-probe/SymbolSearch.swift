import ArgumentParser
import IndexStore

struct SymbolSearch: AsyncParsableCommand {
  static let configuration = CommandConfiguration(
    commandName: "symbol",
    abstract: "Every non-system symbol whose name matches, with all of its occurrences and their relations."
  )

  @OptionGroup var options: StoreOptions

  @Argument(help: "Text the symbol's name contains, or equals with --exact.")
  var name: String

  @Flag(help: "Match the whole name.")
  var exact = false

  struct Relation: Comparable {
    let roles: UInt64
    let name: String
    let usr: String

    static func < (lhs: Relation, rhs: Relation) -> Bool {
      (lhs.usr, lhs.roles, lhs.name) < (rhs.usr, rhs.roles, rhs.name)
    }
  }

  struct Occurrence: Comparable {
    let file: String
    let line: Int
    let column: Int
    let roles: UInt64
    let record: String
    let modules: String
    let relations: [Relation]

    static func < (lhs: Occurrence, rhs: Occurrence) -> Bool {
      (lhs.file, lhs.line, lhs.column, lhs.record, lhs.roles) < (rhs.file, rhs.line, rhs.column, rhs.record, rhs.roles)
    }
  }

  func run() async throws {
    let loaded = try await options.open()
    var variants: [String: Set<SymbolInfo>] = [:]
    var occurrences: [String: [Occurrence]] = [:]
    var declared: Set<String> = []
    let declaring = IndexStoreSymbolRoles([.declaration, .definition])

    for recordName in loaded.recordNames(user: true) {
      let record = try loaded.store.record(named: recordName)
      var matching: Set<String> = []
      record.symbols(cache: false).forEach { symbol in
        let symbolName = symbol.name.string
        if exact ? symbolName == name : symbolName.contains(name) {
          matching.insert(symbol.usr.string)
        }
        return .continue
      }
      guard !matching.isEmpty else { continue }
      let reference = loaded.records[recordName]!
      let file = reference.filePaths.sorted().joined(separator: " | ")
      let modules = reference.modules.sorted().joined(separator: ",")
      record.occurrences.forEach { occurrence in
        let info = SymbolInfo(occurrence.symbol)
        guard matching.contains(info.usr) else { return .continue }
        variants[info.usr, default: []].insert(info)
        if !occurrence.roles.isDisjoint(with: declaring) { declared.insert(info.usr) }
        let relations = occurrence.relations.map { relation in
          Relation(roles: relation.roles.rawValue, name: relation.symbol.name.string, usr: relation.symbol.usr.string)
        }
        let position = occurrence.position
        occurrences[info.usr, default: []].append(
          Occurrence(
            file: file, line: position.line, column: position.column, roles: occurrence.roles.rawValue,
            record: recordName, modules: modules, relations: relations.sorted()
          )
        )
        return .continue
      }
    }

    let shown = declared.compactMap { usr in variants[usr].map { (usr, $0.sorted(by: SymbolInfo.order)) } }
      .sorted { ($0.1[0].name, $0.0) < ($1.1[0].name, $1.0) }
    let referencedOnly = variants.count - shown.count
    print("symbols matching \(exact ? "exactly " : "")\"\(name)\" declared in non-system records: \(shown.count)"
      + " (matching names referenced but not declared there: \(referencedOnly))")
    for (usr, infos) in shown {
      print("")
      print("\(infos[0].name)\t\(usr)")
      for info in infos {
        print(
          "  kind \(info.kindDescription)\tlanguage \(info.languageDescription)\tproperties \(info.propertiesDescription)"
        )
      }
      let all = occurrences[usr, default: []].sorted()
      print("  occurrences: \(all.count)")
      for occurrence in all {
        print(
          "    \(occurrence.file):\(occurrence.line):\(occurrence.column)\t\(Roles.describe(occurrence.roles))"
            + "\t[\(occurrence.modules)] \(occurrence.record)"
        )
        for relation in occurrence.relations {
          print("      \(Roles.describe(relation.roles))\t\(relation.name)\t\(relation.usr)")
        }
      }
    }
  }
}

extension SymbolInfo {
  static func order(_ lhs: SymbolInfo, _ rhs: SymbolInfo) -> Bool {
    (lhs.name, lhs.kind.rawValue, lhs.subKind.rawValue, lhs.language, lhs.properties)
      < (rhs.name, rhs.kind.rawValue, rhs.subKind.rawValue, rhs.language, rhs.properties)
  }
}
