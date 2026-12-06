import ArgumentParser
import Foundation
import IndexStore

/// Retention rules the sweep can add on top of the naive reachability pass, in the order the spike adds them. The
/// last two are stand-ins for what the index lacks: `static-main` for reading `@main`, `resource-classes` reads
/// files beside the sources.
enum Rule: String, CaseIterable, ExpressibleByArgument, Sendable {
  /// Witness relations recorded at a conformance declared apart from the witness (`extension T: P {}`) count
  /// like those on the witness's own definition.
  case conformanceSiteWitnesses = "conformance-site-witnesses"
  /// A member that overrides or witnesses a declaration defined outside the first-party records is
  /// reachable once the type it belongs to is.
  case externalOverrides = "external-overrides"
  /// A deinitializer is reachable once its type is.
  case deinitializers
  /// An `@objc` member (a `c:` USR) is reachable once its type is: selectors, KVC and Interface Builder name it
  /// by string.
  case objcMembers = "objc-members"
  /// Stand-in for the enclosing declaration of a reference the index gives no container (an enum case's
  /// associated value, a typealias's right-hand side, an attribute): the written definition before it on
  /// its line, else the next one after it.
  case freeReferencePosition = "free-reference-position"
  /// The stored properties and `CodingKeys` of a type that conforms to `Encodable` or `Decodable` are reachable
  /// once the type is: synthesized conformances use them and the index records no such use.
  case codable
  /// Every case of an enum with a raw type or a `CaseIterable`, `CodingKey` or `Decodable` conformance is
  /// reachable once the enum is: synthesized `init(rawValue:)`, `allCases` and `init(from:)` build them.
  case enumCases = "enum-cases"
  /// A type that conforms to a protocol of the `AppIntents` module is an entry point: the system finds it from
  /// the metadata the build extracts.
  case appIntents = "app-intents"
  /// Stand-in for `@main`, which the index does not record: an unreferenced `static func main()` is an entry
  /// point. The real rule reads the attribute from the source.
  case staticMain = "static-main"
  /// A class a scripting definition (`cocoa class`) or an `NSPrincipalClass` (property list or build setting)
  /// names is an entry point: the runtime instantiates it by name. Reads files beside the sources.
  case resourceClasses = "resource-classes"
}

enum SweepReport: String, ExpressibleByArgument, Sendable {
  /// First-party declarations no root reaches.
  case unreachable
  /// Declarations outside test modules that the test roots reach and the production roots don't.
  case testsOnly = "tests-only"
  /// Diagnostic: references outside `main.swift` that name no containing declaration.
  case freeReferences = "free-references"
  /// Diagnostic: written parameters no reference names, by the kind of function they belong to.
  case parameters
  /// Diagnostic: stored properties by the read and write roles of their references.
  case propertyRoles = "property-roles"
  /// Diagnostic: imports of a module that defines nothing the importing file references.
  case imports
  /// Diagnostic: declarations by whether another module uses them.
  case crossModule = "cross-module"
}

struct Sweep: AsyncParsableCommand {
  static let configuration = CommandConfiguration(
    abstract: "Index-only reachability over the first-party records: print the declarations no root reaches."
  )

  @OptionGroup var options: StoreOptions

  @Option(help: "The checkout the store indexes; only sources under it are first-party, and paths print relative to it.")
  var rootDir: String

  @Option(help: "A path prefix, relative to --root-dir, whose sources are not first-party. Repeatable.")
  var exclude: [String] = ["DerivedData/", ".build/"]

  @Option(name: .customLong("rule"), help: "A retention rule to add. Repeatable.")
  var rules: [Rule] = []

  @Flag(help: "Add every rule.")
  var allRules = false

  @Option(
    help: """
      unreachable; tests-only (what the test roots alone reach outside test modules); or a diagnostic: \
      free-references, parameters, property-roles, imports, cross-module.
      """
  )
  var report: SweepReport = .unreachable

  @Flag(help: "Print one tab-separated line per finding with the symbol's USRs and graph facts.")
  var explain = false

  @Flag(help: "Leave out members of a reported type, and print a module none of whose declarations is reached as one line.")
  var collapse = false

  func run() async throws {
    let clock = ContinuousClock()
    let start = clock.now
    let loaded = try await options.open()
    let root = URL(fileURLWithPath: rootDir).standardizedFileURL.path + "/"
    let excluded = exclude.map { root + $0 }
    func isFirstParty(_ path: String) -> Bool {
      path.hasPrefix(root) && !excluded.contains { path.hasPrefix($0) }
    }

    // Record name → (source file, modules), for every record a first-party unit names.
    var firstPartyRecords: [String: (file: String, modules: Set<String>)] = [:]
    for unit in loaded.units where !unit.isSystem && isFirstParty(unit.mainFile) {
      for dependency in unit.dependencies where dependency.kind == .record && !dependency.isSystem {
        guard isFirstParty(dependency.filePath) else { continue }
        firstPartyRecords[dependency.name, default: (dependency.filePath, [])].modules.insert(unit.moduleName)
      }
    }

    var graph = Graph()
    for name in firstPartyRecords.keys.sorted() {
      let entry = firstPartyRecords[name]!
      let file = graph.fileID(String(entry.file.dropFirst(root.count)))
      // A record a single module names; a record named by several would carry several module USRs.
      let module = graph.moduleID(entry.modules.sorted().joined(separator: ","))
      try graph.add(loaded.store.record(named: name), file: file, module: module)
    }
    let read = clock.now

    let active = Set(allRules ? Rule.allCases : rules)
    let resourceClasses = active.contains(.resourceClasses)
      ? ResourceNames.classNames(under: root, excluding: exclude) : []
    let reachability = Reachability(graph: graph, rules: active, resourceClasses: resourceClasses)
    let testModules = reachability.testModules
    let all = reachability.run(roots: reachability.roots(includingTests: true))
    let production = report == .testsOnly ? reachability.run(roots: reachability.roots(includingTests: false)) : []
    let swept = clock.now

    let findings = Findings(graph: graph)
    var lines: [Findings.Key]
    // The traversal a reported declaration is missing from.
    let missing: [Bool]
    switch report {
    case .unreachable:
      missing = all
      lines = findings.keys { !$0.contains { all[Int($0)] } }
    case .testsOnly:
      missing = production
      lines = findings.keys { ids in
        ids.contains { all[Int($0)] } && !ids.contains { production[Int($0)] }
          && !ids.allSatisfy { graph.definingModules[Int($0)].isSubset(of: testModules) }
      }
    case .parameters, .propertyRoles, .imports, .crossModule:
      missing = all
      lines = []
      let output: [String]
      switch report {
      case .parameters: output = Analyses.parameters(graph, bases: reachability.bases(of:))
      case .propertyRoles: output = Analyses.propertyRoles(graph, reached: all)
      case .crossModule: output = Analyses.crossModule(graph, testModules: testModules)
      default:
        output = Analyses.imports(
          graph, definers: try Analyses.definers(of: graph, loaded: loaded),
          firstPartyModules: Set(firstPartyRecords.values.flatMap(\.modules))
        )
      }
      for line in output { Swift.print(line) }
    case .freeReferences:
      missing = all
      lines = []
      let containers = PositionalContainers(graph: graph)
      for reference in graph.freeReferences where graph.isDefined(reference.target) {
        let file = graph.files[Int(reference.location.file)]
        guard (file as NSString).lastPathComponent != "main.swift" else { continue }
        let target = Int(reference.target)
        let container = containers.container(of: reference).map { id in
          let placement = graph.definitions[Int(id)].contains { $0.line == reference.location.line } ? "same line" : "next"
          return "\(placement) \(SymbolKindText(kind: graph.kinds[Int(id)], subKind: graph.subKinds[Int(id)])) \(graph.names[Int(id)])"
        } ?? "none"
        Swift.print(
          "\(file):\(reference.location.line):\(reference.location.column)\t\(Roles.describe(reference.roles))\t"
            + "\(SymbolKindText(kind: graph.kinds[target], subKind: graph.subKinds[target]))\t\(graph.names[target])"
            + "\t\(container)"
        )
      }
    }
    var collapsedModules: [(name: String, count: Int)] = []
    if collapse, report != .freeReferences {
      (collapsedModules, lines) = findings.collapse(lines, reached: missing)
      for module in collapsedModules {
        Swift.print("module \(module.name): none of its \(module.count) declarations is reached")
      }
      if !collapsedModules.isEmpty, !lines.isEmpty { Swift.print("") }
    }
    findings.print(lines, explain: explain, reached: all)

    var stderr = StandardError()
    let rulesText = active.map(\.rawValue).sorted().joined(separator: ",")
    Swift.print(
      "sweep: \(graph.recordCount) records, \(graph.occurrenceCount) occurrences, \(graph.count) symbols, "
        + "\(findings.keys.count) declarations considered, \(lines.count) reported (\(report.rawValue))"
        + (collapse ? " plus \(collapsedModules.count) whole modules, " : ", ")
        + "rules [\(rulesText)], test modules \(testModules.count), "
        + "read \(seconds(read - start))s, sweep \(seconds(swept - read))s, peak RSS \(peakResidentMegabytes()) MB",
      to: &stderr
    )
  }
}

/// Marks what the roots reach.
struct Reachability {
  let graph: Graph
  let rules: Set<Rule>
  /// Owner → owners it uses, extends or inherits from.
  private var adjacency: [[Int32]]
  /// Base owner → overriding or witnessing members.
  private var overriders: [[Int32]]
  /// Nominal type → its overriding or witnessing members.
  private var membersAwaitingNominal: [[Int32]]
  /// Member → the declarations it overrides or witnesses.
  private var bases: [[Int32]]
  /// Nominal type → members a rule keeps once the type is reachable.
  private var retainedWithNominal: [[Int32]]
  /// Roots the rules add, in either traversal.
  private var ruleRoots: [Int32] = []
  /// Test content records the Swift Testing macros emit, and the modules holding them.
  private(set) var testRoots: [Int32] = []
  private(set) var testModules: Set<Int32> = []

  init(graph: Graph, rules: Set<Rule>, resourceClasses: Set<String>) {
    self.graph = graph
    self.rules = rules
    adjacency = Array(repeating: [], count: graph.count)
    overriders = Array(repeating: [], count: graph.count)
    membersAwaitingNominal = Array(repeating: [], count: graph.count)
    retainedWithNominal = Array(repeating: [], count: graph.count)
    var bases = graph.overrideBases
    if rules.contains(.conformanceSiteWitnesses) {
      for (witness, requirement) in graph.conformanceSiteOverrides where graph.isDefined(witness) {
        if !bases[Int(witness)].contains(requirement) { bases[Int(witness)].append(requirement) }
      }
    }
    self.bases = bases
    for (from, to) in graph.useEdges + graph.baseEdges {
      let source = graph.owner(from)
      let target = graph.owner(to)
      if source != target { adjacency[Int(source)].append(target) }
    }
    if rules.contains(.freeReferencePosition) { addPositionalContainers() }

    let conformance = Conformance(graph: graph)
    var hasWrittenAccessor = [Bool](repeating: false, count: graph.count)
    for id in 0..<graph.count where graph.accessorOwners[id] >= 0 && !graph.implicitOnly[id] {
      hasWrittenAccessor[Int(graph.accessorOwners[id])] = true
    }

    for id in 0..<Int32(graph.count) where graph.isDefined(id) {
      let index = Int(id)
      let kind = graph.kinds[index]
      let isOwner = graph.owner(id) == id
      if isOwner {
        let parent = graph.parents[index]
        if parent >= 0 { adjacency[index].append(graph.owner(parent)) }
        let extended = graph.extendedTypes[index]
        if kind == .extension, extended >= 0 { adjacency[index].append(extended) }
      }
      let nominal = graph.nominal(id)
      if !bases[index].isEmpty {
        for base in bases[index] { overriders[Int(graph.owner(base))].append(id) }
        if nominal >= 0 {
          membersAwaitingNominal[Int(nominal)].append(id)
        } else if rules.contains(.externalOverrides), bases[index].contains(where: { !graph.isDefined($0) }) {
          ruleRoots.append(id)
        }
      }
      if graph.names[index].hasPrefix("$s"), graph.names[index].contains("testContentRecord") {
        testRoots.append(id)
        testModules.formUnion(graph.definingModules[index])
      }
      guard isOwner else { continue }
      if rules.contains(.staticMain), kind == .staticMethod, graph.names[index] == "main()" {
        ruleRoots.append(id)
      }
      if rules.contains(.appIntents), Conformance.isType(kind), conformance.conformsToModule(id, "AppIntents") {
        ruleRoots.append(id)
      }
      if kind == .class, resourceClasses.contains(graph.names[index]) { ruleRoots.append(id) }
      guard nominal >= 0 else { continue }
      var retained = false
      if rules.contains(.objcMembers), graph.usrs[index].hasPrefix("c:") { retained = true }
      if rules.contains(.deinitializers), kind == .destructor { retained = true }
      if rules.contains(.codable), conformance.conforms(nominal, toAnyOf: Conformance.codable) {
        let storedProperty = kind == .instanceProperty && !hasWrittenAccessor[index]
        let codingKeys = graph.names[index] == "CodingKeys"
        if storedProperty || codingKeys { retained = true }
      }
      if rules.contains(.enumCases), kind == .enumConstant, conformance.buildsCases(nominal) { retained = true }
      if retained { retainedWithNominal[Int(nominal)].append(id) }
    }
  }

  /// Gives each free reference outside `main.swift` the container `PositionalContainers` assigns it.
  private mutating func addPositionalContainers() {
    let containers = PositionalContainers(graph: graph)
    for reference in graph.freeReferences {
      guard let container = containers.container(of: reference) else { continue }
      let source = graph.owner(container)
      let target = graph.owner(reference.target)
      if source != target { adjacency[Int(source)].append(target) }
    }
  }

  /// What a member overrides or witnesses, under the active rules.
  func bases(of id: Int32) -> [Int32] { bases[Int(id)] }

  func roots(includingTests: Bool) -> [Int32] {
    var roots: [Int32] = []
    for reference in graph.freeReferences {
      guard (graph.files[Int(reference.location.file)] as NSString).lastPathComponent == "main.swift" else {
        continue
      }
      roots.append(reference.target)
    }
    if includingTests { roots += testRoots }
    roots += ruleRoots.filter { includingTests || graph.definingModules[Int($0)].isDisjoint(with: testModules) }
    return roots
  }

  /// Returns, per symbol id, whether the roots reach it.
  func run(roots: [Int32]) -> [Bool] {
    var reached = [Bool](repeating: false, count: graph.count)
    var queue: [Int32] = []
    func reach(_ id: Int32) {
      let owner = graph.owner(id)
      if !reached[Int(owner)] {
        reached[Int(owner)] = true
        queue.append(owner)
      }
    }
    for root in roots { reach(root) }
    var next = 0
    while next < queue.count {
      let current = queue[next]
      next += 1
      for target in adjacency[Int(current)] { reach(target) }
      for member in retainedWithNominal[Int(current)] { reach(member) }
      for member in overriders[Int(current)] {
        let nominal = graph.nominal(member)
        if nominal < 0 || reached[Int(nominal)] { reach(member) }
      }
      for member in membersAwaitingNominal[Int(current)] {
        let memberBases = bases[Int(member)]
        if memberBases.contains(where: { reached[Int(graph.owner($0))] }) {
          reach(member)
        } else if rules.contains(.externalOverrides), memberBases.contains(where: { !graph.isDefined($0) }) {
          reach(member)
        }
      }
    }
    return reached
  }
}

/// Stand-in for lexical containment of a reference the index gives no container: the written definition before
/// it on its line, else the next written definition, in the same file and module. `main.swift` references have none:
/// they are top-level code.
struct PositionalContainers {
  let graph: Graph
  private var definitionsByFile: [Int64: [WrittenDefinition]] = [:]

  init(graph: Graph) {
    self.graph = graph
    for definition in graph.writtenDefinitions {
      definitionsByFile[Self.key(definition.location.file, definition.module), default: []].append(definition)
    }
    for key in definitionsByFile.keys {
      definitionsByFile[key]!.sort { ($0.location, $0.symbol) < ($1.location, $1.symbol) }
    }
  }

  private static func key(_ file: Int32, _ module: Int32) -> Int64 { Int64(file) << 32 | Int64(module) }

  func container(of reference: FreeReference) -> Int32? {
    guard (graph.files[Int(reference.location.file)] as NSString).lastPathComponent != "main.swift" else { return nil }
    guard let definitions = definitionsByFile[Self.key(reference.location.file, reference.module)] else { return nil }
    let after = definitions.firstIndex { $0.location > reference.location } ?? definitions.count
    if after > 0, definitions[after - 1].location.line == reference.location.line {
      return definitions[after - 1].symbol
    }
    return after < definitions.count ? definitions[after].symbol : nil
  }
}

/// What a type inherits from or conforms to, through first-party supertypes, by USR.
struct Conformance {
  static let codable: Set<String> = ["s:SE", "s:Se"]
  /// Protocols whose synthesized members construct an enum's cases.
  static let caseBuilding: Set<String> = ["s:s12CaseIterableP", "s:s9CodingKeyP", "s:Se", "s:SY"]

  let graph: Graph
  /// Type → its direct supertypes and protocols, conformances declared in extensions included.
  private let supertypes: [[Int32]]

  init(graph: Graph) {
    self.graph = graph
    var supertypes = [[Int32]](repeating: [], count: graph.count)
    for (from, to) in graph.baseEdges {
      let subtype = graph.kinds[Int(from)] == .extension ? graph.extendedTypes[Int(from)] : from
      if subtype >= 0 { supertypes[Int(subtype)].append(to) }
    }
    self.supertypes = supertypes
  }

  static func isType(_ kind: IndexStoreSymbol.Kind) -> Bool {
    kind == .struct || kind == .class || kind == .enum
  }

  /// Every supertype and protocol the type reaches, itself excluded.
  func ancestors(of type: Int32) -> Set<Int32> {
    var seen: Set<Int32> = []
    var stack = supertypes[Int(type)]
    while let next = stack.popLast() {
      guard seen.insert(next).inserted else { continue }
      stack += supertypes[Int(next)]
    }
    return seen
  }

  func conforms(_ type: Int32, toAnyOf usrs: Set<String>) -> Bool {
    ancestors(of: type).contains { usrs.contains(graph.usrs[Int($0)]) }
  }

  /// Whether a supertype or protocol is a Swift declaration of the named module.
  func conformsToModule(_ type: Int32, _ module: String) -> Bool {
    ancestors(of: type).contains { swiftModule(ofUSR: graph.usrs[Int($0)]) == module }
  }

  /// An enum whose cases synthesized code builds: it has a raw type or a case-building conformance.
  func buildsCases(_ enumType: Int32) -> Bool {
    guard graph.kinds[Int(enumType)] == .enum else { return false }
    let direct = supertypes[Int(enumType)]
    if direct.contains(where: { graph.kinds[Int($0)] != .protocol && graph.kinds[Int($0)] != .typealias }) {
      return true
    }
    return conforms(enumType, toAnyOf: Conformance.caseBuilding)
  }
}

/// The module a Swift USR's mangled context starts with: `s:10AppIntents…` → `AppIntents`.
func swiftModule(ofUSR usr: String) -> String? {
  guard usr.hasPrefix("s:") else { return nil }
  let mangled = usr.dropFirst(2)
  let digits = mangled.prefix { $0.isNumber }
  guard let length = Int(digits), length > 0 else { return nil }
  let name = mangled.dropFirst(digits.count).prefix(length)
  return name.count == length ? String(name) : nil
}

/// The declarations a sweep can report, keyed by source position so that a file compiled into two
/// modules reports once.
struct Findings {
  struct Key: Hashable, Comparable {
    let file: String
    let line: Int32
    let column: Int32
    let kind: String
    let name: String

    static func < (lhs: Key, rhs: Key) -> Bool {
      (lhs.file, lhs.line, lhs.column, lhs.kind, lhs.name) < (rhs.file, rhs.line, rhs.column, rhs.kind, rhs.name)
    }
  }

  let graph: Graph
  /// Key → the symbol ids defined there, in id order.
  let keys: [Key: [Int32]]

  init(graph: Graph) {
    self.graph = graph
    var keys: [Key: [Int32]] = [:]
    for id in 0..<Int32(graph.count) where Findings.isReportable(id, in: graph) {
      let index = Int(id)
      let location = graph.definitions[index].min()!
      let info = SymbolKindText(kind: graph.kinds[index], subKind: graph.subKinds[index])
      let key = Key(
        file: graph.files[Int(location.file)], line: location.line, column: location.column,
        kind: info.description, name: graph.names[index]
      )
      keys[key, default: []].append(id)
    }
    self.keys = keys
  }

  /// A declaration someone wrote and could delete: not synthesized, not an accessor or parameter, not an
  /// extension (its members report instead), not a macro expansion.
  static func isReportable(_ id: Int32, in graph: Graph) -> Bool {
    let index = Int(id)
    guard graph.isDefined(id), !graph.implicitOnly[index] else { return false }
    guard graph.languages[index] == IndexStoreLanguage.swift.rawValue else { return false }
    guard graph.accessorOwners[index] < 0 else { return false }
    switch graph.kinds[index] {
    case .extension, .parameter, .module: return false
    default: break
    }
    if graph.subKinds[index] == .swiftGenericTypeParam { return false }
    if graph.names[index].hasPrefix("$") { return false }
    return true
  }

  func keys(where predicate: ([Int32]) -> Bool) -> [Key] {
    keys.filter { predicate($0.value) }.map(\.key).sorted()
  }

  /// The modules none of whose declarations `reached` marks, with their declaration counts, and the reported keys
  /// left once those modules' keys and the members of a reported type are taken out.
  func collapse(_ lines: [Key], reached: [Bool]) -> ([(name: String, count: Int)], [Key]) {
    func module(of key: Key) -> String {
      Set(keys[key]!.flatMap { graph.definingModules[Int($0)] }).map { graph.modules[Int($0)] }.sorted()
        .joined(separator: ",")
    }
    var declarations: [String: Int] = [:]
    var touched: Set<String> = []
    for (key, ids) in keys {
      let name = module(of: key)
      declarations[name, default: 0] += 1
      if ids.contains(where: { reached[Int($0)] }) { touched.insert(name) }
    }
    let reportedModules = Set(lines.map(module(of:)))
    let whole = declarations.filter { !touched.contains($0.key) && reportedModules.contains($0.key) }
    var keyOf: [Int32: Key] = [:]
    for (key, ids) in keys { for id in ids { keyOf[id] = key } }
    let reported = Set(lines)
    let kept = lines.filter { key in
      guard whole[module(of: key)] == nil else { return false }
      for id in keys[key]! {
        var enclosing = graph.nominal(id)
        var steps = 0
        while enclosing >= 0, steps < 32 {
          if let enclosingKey = keyOf[enclosing], reported.contains(enclosingKey) { return false }
          enclosing = graph.nominal(enclosing)
          steps += 1
        }
      }
      return true
    }
    return (whole.map { ($0.key, $0.value) }.sorted { $0.name < $1.name }, kept)
  }

  func print(_ lines: [Key], explain: Bool, reached: [Bool]) {
    var previousFile: String?
    for key in lines {
      if explain {
        Swift.print(explanation(key, reached: reached))
        continue
      }
      if let previousFile, previousFile != key.file { Swift.print("") }
      previousFile = key.file
      Swift.print("\(key.file):\(key.line):\(key.column) \(key.kind) \(key.name)")
    }
  }

  private func explanation(_ key: Key, reached: [Bool]) -> String {
    let ids = keys[key]!
    var facts: Set<String> = []
    for id in ids {
      let index = Int(id)
      if graph.usrs[index].hasPrefix("c:") { facts.insert("objc") }
      for base in graph.overrideBases[index] {
        facts.insert(graph.isDefined(base) ? "overrides-first-party" : "overrides-external")
      }
      let nominal = graph.nominal(id)
      if nominal >= 0 { facts.insert(reached[Int(nominal)] ? "nominal-reached" : "nominal-unreached") }
    }
    let modules = Set(ids.flatMap { graph.definingModules[Int($0)] }).map { graph.modules[Int($0)] }.sorted()
    let externalBases = Set(ids.flatMap { id in
      (graph.overrideBases[Int(id)] + graph.conformanceSiteOverrides.filter { $0.witness == id }.map(\.requirement))
        .filter { !graph.isDefined($0) }.map { graph.usrs[Int($0)] }
    }).sorted()
    return [
      "\(key.file):\(key.line):\(key.column)", key.kind, key.name, modules.joined(separator: ","),
      facts.sorted().joined(separator: ","), ids.map { graph.usrs[Int($0)] }.joined(separator: " "),
      externalBases.joined(separator: " "),
    ].joined(separator: "\t")
  }
}

struct SymbolKindText: CustomStringConvertible {
  let kind: IndexStoreSymbol.Kind
  let subKind: IndexStoreSymbol.SubKind

  var description: String {
    switch subKind.rawValue {
    case IndexStoreSymbol.SubKind.none.rawValue: kind.description
    case 1016: "\(kind)/swiftAccessorInit"
    case 1017: "\(kind)/swiftAccessorBorrow"
    case 1018: "\(kind)/swiftAccessorMutate"
    default: "\(kind)/\(subKind)"
    }
  }
}

struct StandardError: TextOutputStream {
  mutating func write(_ string: String) {
    FileHandle.standardError.write(Data(string.utf8))
  }
}

func peakResidentMegabytes() -> Int {
  var usage = rusage()
  getrusage(RUSAGE_SELF, &usage)
  #if os(macOS)
  return Int(usage.ru_maxrss) / (1024 * 1024)
  #else
  return Int(usage.ru_maxrss) / 1024
  #endif
}
