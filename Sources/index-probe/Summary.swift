import ArgumentParser
import Foundation
import IndexStore

struct Summary: AsyncParsableCommand {
  static let configuration = CommandConfiguration(
    abstract: "Counts of units, records, symbols and occurrences, read from every record in the store."
  )

  @OptionGroup var options: StoreOptions

  func run() async throws {
    let clock = ContinuousClock()
    let start = clock.now
    let loaded = try await options.open()
    let unitsRead = clock.now
    var user = RecordTally()
    for name in loaded.recordNames(user: true) {
      try user.add(loaded.store.record(named: name), reference: loaded.records[name]!)
    }
    let userRead = clock.now
    var system = RecordTally()
    for name in loaded.recordNames(user: false) {
      try system.add(loaded.store.record(named: name), reference: loaded.records[name]!)
    }
    let end = clock.now

    printStore(loaded)
    printUnits(loaded)
    user.printSymbols(heading: "non-system records")
    system.printSymbols(heading: "system records")
    user.printDuplicates()
    user.printTests()
    print(
      "time: units \(seconds(unitsRead - start))s, non-system records \(seconds(userRead - unitsRead))s, "
        + "system records \(seconds(end - userRead))s, total \(seconds(end - start))s"
    )
  }

  private func printStore(_ loaded: LoadedStore) {
    let files = FileManager.default
    let versions = ((try? files.contentsOfDirectory(atPath: loaded.path)) ?? []).filter { name in
      name.first == "v" && name.count > 1 && name.dropFirst().allSatisfy(\.isNumber)
    }.sorted()
    print("store: \(loaded.path)")
    print("library: \(loaded.library)")
    print("format: \(versions.joined(separator: " "))")
    for version in versions {
      let root = URL(fileURLWithPath: loaded.path).appendingPathComponent(version)
      let unitFiles = (try? files.contentsOfDirectory(atPath: root.appendingPathComponent("units").path)) ?? []
      let recordsRoot = root.appendingPathComponent("records")
      let buckets = (try? files.contentsOfDirectory(atPath: recordsRoot.path)) ?? []
      let recordFiles = buckets.reduce(0) { total, bucket in
        total + ((try? files.contentsOfDirectory(atPath: recordsRoot.appendingPathComponent(bucket).path))?.count ?? 0)
      }
      print("  \(version): \(unitFiles.count) unit files, \(recordFiles) record files")
    }
    let userRecords = loaded.records.values.count { $0.isUserRecord }
    print(
      "units read: \(loaded.units.count) (system \(loaded.units.count { $0.isSystem }), "
        + "non-system \(loaded.units.count { !$0.isSystem }))"
    )
    print(
      "records named by units: \(loaded.records.count) (non-system \(userRecords), "
        + "system \(loaded.records.count - userRecords))"
    )
  }

  private func printUnits(_ loaded: LoadedStore) {
    print("units by provider:")
    printCounts(Dictionary(grouping: loaded.units, by: \.provider).mapValues(\.count))

    print("unit flags: has-main-file \(loaded.units.count { $0.hasMainFile }), "
      + "is-module \(loaded.units.count { $0.isModule }), is-debug \(loaded.units.count { $0.isDebug })")

    print("units by system/non-system, module, triple:")
    let groups = Dictionary(grouping: loaded.units) { unit in
      "\(unit.isSystem ? "system" : "non-system")\t\(unit.moduleName)\t\(unit.target)"
    }
    printCounts(groups.mapValues(\.count))

    let userUnits = loaded.units.filter { !$0.isSystem }
    let missingMain = userUnits.count { $0.hasMainFile && !FileManager.default.fileExists(atPath: $0.mainFile) }
    print("non-system units whose main file is missing on disk: \(missingMain)")
    let byMainFile = Dictionary(grouping: userUnits, by: \.mainFile).filter { $0.value.count > 1 }
    print("main files named by more than one non-system unit: \(byMainFile.count)")
    for (mainFile, units) in byMainFile.sorted(by: { $0.key < $1.key }).prefix(10) {
      let outputs = units.map { "\($0.moduleName) \($0.target) \($0.outputFile)" }.sorted()
      print("  \(mainFile)")
      for output in outputs { print("    \(output)") }
    }
    let byOutputFile = Dictionary(grouping: loaded.units, by: \.outputFile).filter { $0.value.count > 1 }
    print("output files named by more than one unit: \(byOutputFile.count)")
  }
}

/// Counts gathered from a set of records.
struct RecordTally {
  var records = 0
  var occurrences = 0
  var relations = 0
  var roleCounts = [Int](repeating: 0, count: 64)
  /// Every USR that appears in these records, in any role.
  var usrs: Set<String> = []
  /// Kind description → USRs declared or defined in these records.
  var declaredByKind: [String: Set<String>] = [:]
  /// Property description → USRs declared or defined in these records.
  var declaredByProperty: [String: Set<String>] = [:]
  /// USR → (name, records holding a definition, and the files those records index).
  var definitions: [String: (name: String, records: Set<String>, files: Set<String>)] = [:]
  /// Module → USRs carrying the `unittest` property, declared or defined in that module's records.
  var unitTestsByModule: [String: Set<String>] = [:]

  mutating func add(_ record: IndexStoreRecord, reference: RecordReference) {
    records += 1
    let declaring = IndexStoreSymbolRoles([.declaration, .definition])
    record.symbols(cache: false).forEach { symbol in
      let info = SymbolInfo(symbol)
      usrs.insert(info.usr)
      let roles = symbol.roles
      guard !roles.isDisjoint(with: declaring) else { return .continue }
      declaredByKind[info.kindDescription, default: []].insert(info.usr)
      for component in symbol.properties.components {
        declaredByProperty[component.description, default: []].insert(info.usr)
      }
      if roles.contains(.definition) {
        definitions[info.usr, default: (info.name, [], [])].records.insert(reference.name)
        definitions[info.usr]!.files.formUnion(reference.filePaths)
      }
      if symbol.properties.contains(.unittest) {
        for module in reference.modules { unitTestsByModule[module, default: []].insert(info.usr) }
      }
      return .continue
    }
    record.occurrences.forEach { occurrence in
      occurrences += 1
      var roles = occurrence.roles.rawValue
      while roles != 0 {
        roleCounts[roles.trailingZeroBitCount] += 1
        roles &= roles - 1
      }
      occurrence.relations.forEach { _ in
        relations += 1
        return .continue
      }
      return .continue
    }
  }

  func printSymbols(heading: String) {
    print("\(heading): \(records) records, \(usrs.count) distinct USRs, \(occurrences) occurrences, \(relations) relations")
    print("  declared or defined symbols by kind (distinct USRs): \(declaredByKind.values.reduce(0) { $0 + $1.count })")
    printCounts(declaredByKind.mapValues(\.count), indent: "    ")
    print("  declared or defined symbols by property (distinct USRs):")
    printCounts(declaredByProperty.mapValues(\.count), indent: "    ")
    print("  occurrences by role (an occurrence counts once per role it carries):")
    for bit in 0..<64 where roleCounts[bit] > 0 {
      print("    \(Roles.name(ofBit: bit))\t\(roleCounts[bit])")
    }
  }

  func printDuplicates() {
    let duplicated = definitions.filter { $0.value.records.count > 1 }
    let sameFile = duplicated.count { $0.value.files.count == 1 }
    print(
      "USRs defined in more than one non-system record: \(duplicated.count) "
        + "(one file: \(sameFile), several files: \(duplicated.count - sameFile))"
    )
    let examples = duplicated.sorted { ($0.value.name, $0.key) < ($1.value.name, $1.key) }
    for (usr, definition) in examples.prefix(15) {
      print("  \(definition.name) \(usr): \(definition.records.count) records, files \(definition.files.sorted())")
    }
  }

  func printTests() {
    print("symbols with the unittest property, by module:")
    printCounts(unitTestsByModule.mapValues(\.count), indent: "  ")
  }
}

func printCounts(_ counts: [String: Int], indent: String = "  ") {
  for (key, count) in counts.sorted(by: { $0.key < $1.key }) {
    print("\(indent)\(key)\t\(count)")
  }
}

func seconds(_ duration: Duration) -> String {
  let (whole, attoseconds) = duration.components
  let milliseconds = whole * 1000 + attoseconds / 1_000_000_000_000_000
  return "\(milliseconds / 1000).\(String(milliseconds % 1000).leftPadded(to: 3))"
}

extension String {
  func leftPadded(to width: Int) -> String {
    String(repeating: "0", count: max(0, width - count)) + self
  }
}
