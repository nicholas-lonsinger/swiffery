import Foundation
import IndexStore

/// Where a symbol is defined, as one source position.
struct Location: Hashable, Comparable, Sendable {
  let file: Int32
  let line: Int32
  let column: Int32

  static func < (lhs: Location, rhs: Location) -> Bool {
    (lhs.file, lhs.line, lhs.column) < (rhs.file, rhs.line, rhs.column)
  }
}

/// A reference occurrence that carries no relation naming the declaration it sits in.
struct FreeReference: Sendable {
  let target: Int32
  let location: Location
  let module: Int32
  let roles: UInt64
}

/// One definition occurrence that is neither implicit nor a parameter or accessor.
struct WrittenDefinition: Sendable {
  let symbol: Int32
  let location: Location
  let module: Int32
}

/// The declaration/reference graph of the first-party records of a store, keyed by interned USR.
///
/// Every array below is indexed by symbol id. A symbol that only appears as a reference (a system or
/// third-party declaration) has an id but no definition.
struct Graph {
  var ids: [String: Int32] = [:]
  var usrs: [String] = []
  var names: [String] = []
  var kinds: [IndexStoreSymbol.Kind] = []
  var subKinds: [IndexStoreSymbol.SubKind] = []
  var properties: [UInt64] = []
  var languages: [UInt8] = []

  /// Definition positions in first-party records; empty for symbols defined elsewhere.
  var definitions: [[Location]] = []
  /// True while every definition occurrence of the symbol carries the `implicit` role.
  var implicitOnly: [Bool] = []
  /// Module of each first-party definition, as an index into `modules`.
  var definingModules: [Set<Int32>] = []
  /// The `childOf` target of the symbol's definition.
  var parents: [Int32] = []
  /// The `accessorOf` target of the symbol's definition.
  var accessorOwners: [Int32] = []
  /// For an extension: the type its `extendedBy` reference names.
  var extendedTypes: [Int32] = []
  /// The `overrideOf` targets of the symbol's definition: overridden members and witnessed requirements.
  var overrideBases: [[Int32]] = []
  /// Witness → requirement pairs recorded at a conformance declared apart from the witness.
  var conformanceSiteOverrides: [(witness: Int32, requirement: Int32)] = []

  /// Container → target, from reference occurrences' `containedBy`/`calledBy` relations.
  var useEdges: [(from: Int32, to: Int32)] = []
  /// Subtype → supertype or protocol, from reference occurrences' `baseOf` relations.
  var baseEdges: [(from: Int32, to: Int32)] = []
  var freeReferences: [FreeReference] = []
  var writtenDefinitions: [WrittenDefinition] = []

  /// Reference occurrences per symbol, and those carrying the `read` and the `write` role.
  var referenceCounts: [Int32] = []
  var readCounts: [Int32] = []
  var writeCounts: [Int32] = []
  /// Reference occurrences carrying both roles, and neither.
  var readWriteCounts: [Int32] = []
  var neitherCounts: [Int32] = []
  /// File → module symbols its import declarations name (reference occurrences of a module with no relation).
  var imports: [Int32: [(module: Int32, location: Location)]] = [:]
  /// File → every symbol it references.
  var referencedByFile: [Int32: Set<Int32>] = [:]

  var files: [String] = []
  var fileIDs: [String: Int32] = [:]
  var modules: [String] = []
  var moduleIDs: [String: Int32] = [:]

  /// Records read, occurrences read.
  var recordCount = 0
  var occurrenceCount = 0

  mutating func intern(_ symbol: borrowing IndexStoreSymbol) -> Int32 {
    let usr = symbol.usr.string
    if let id = ids[usr] { return id }
    let id = Int32(usrs.count)
    ids[usr] = id
    usrs.append(usr)
    names.append(symbol.name.string)
    kinds.append(symbol.kind)
    subKinds.append(symbol.subKind)
    properties.append(symbol.properties.rawValue)
    languages.append(symbol.language.rawValue)
    definitions.append([])
    implicitOnly.append(true)
    definingModules.append([])
    parents.append(-1)
    accessorOwners.append(-1)
    extendedTypes.append(-1)
    overrideBases.append([])
    referenceCounts.append(0)
    readCounts.append(0)
    writeCounts.append(0)
    readWriteCounts.append(0)
    neitherCounts.append(0)
    return id
  }

  mutating func fileID(_ path: String) -> Int32 {
    if let id = fileIDs[path] { return id }
    let id = Int32(files.count)
    fileIDs[path] = id
    files.append(path)
    return id
  }

  mutating func moduleID(_ name: String) -> Int32 {
    if let id = moduleIDs[name] { return id }
    let id = Int32(modules.count)
    moduleIDs[name] = id
    modules.append(name)
    return id
  }

  /// Reads one first-party record.
  mutating func add(_ record: IndexStoreRecord, file: Int32, module: Int32) {
    recordCount += 1
    let declaring = IndexStoreSymbolRoles([.declaration, .definition])
    let using = IndexStoreSymbolRoles([.containedBy, .calledBy])
    record.occurrences.forEach { occurrence in
      occurrenceCount += 1
      let symbol = intern(occurrence.symbol)
      let roles = occurrence.roles
      let position = occurrence.position
      let location = Location(file: file, line: Int32(position.line), column: Int32(position.column))
      if !roles.isDisjoint(with: declaring) {
        definitions[Int(symbol)].append(location)
        definingModules[Int(symbol)].insert(module)
        if !roles.contains(.implicit) { implicitOnly[Int(symbol)] = false }
        var isAccessor = false
        occurrence.relations.forEach { relation in
          let target = intern(relation.symbol)
          let relationRoles = relation.roles
          if relationRoles.contains(.accessorOf) {
            isAccessor = true
            accessorOwners[Int(symbol)] = target
          } else if relationRoles.contains(.childOf) {
            parents[Int(symbol)] = target
          }
          if relationRoles.contains(.overrideOf), !overrideBases[Int(symbol)].contains(target) {
            overrideBases[Int(symbol)].append(target)
          }
          return .continue
        }
        if !roles.contains(.implicit), !isAccessor, kinds[Int(symbol)] != .parameter {
          writtenDefinitions.append(WrittenDefinition(symbol: symbol, location: location, module: module))
        }
        return .continue
      }
      if !roles.contains(.reference) {
        // A witness whose conformance is declared somewhere else than the witness: the relation sits at the
        // conformance, on an occurrence of the witness that neither defines nor references it.
        if roles.contains(.overrideOf) {
          occurrence.relations.forEach { relation in
            if relation.roles.contains(.overrideOf) {
              conformanceSiteOverrides.append((symbol, intern(relation.symbol)))
            }
            return .continue
          }
        }
        return .continue
      }
      referenceCounts[Int(symbol)] += 1
      if roles.contains(.read) { readCounts[Int(symbol)] += 1 }
      if roles.contains(.write) { writeCounts[Int(symbol)] += 1 }
      if roles.isSuperset(of: [.read, .write]) { readWriteCounts[Int(symbol)] += 1 }
      if roles.isDisjoint(with: [.read, .write]) { neitherCounts[Int(symbol)] += 1 }
      referencedByFile[file, default: []].insert(symbol)
      var contained = false
      occurrence.relations.forEach { relation in
        let relationRoles = relation.roles
        if !relationRoles.isDisjoint(with: using) {
          useEdges.append((intern(relation.symbol), symbol))
          contained = true
        }
        if relationRoles.contains(.baseOf) {
          baseEdges.append((intern(relation.symbol), symbol))
          contained = true
        }
        if relationRoles.contains(.extendedBy) {
          extendedTypes[Int(intern(relation.symbol))] = symbol
          contained = true
        }
        return .continue
      }
      if !contained, kinds[Int(symbol)] == .module {
        imports[file, default: []].append((symbol, location))
      } else if !contained {
        freeReferences.append(
          FreeReference(target: symbol, location: location, module: module, roles: roles.rawValue)
        )
      }
      return .continue
    }
  }

  var count: Int { usrs.count }

  func isDefined(_ id: Int32) -> Bool { !definitions[Int(id)].isEmpty }

  /// The node a symbol's uses count toward: an accessor counts toward its property or subscript, a
  /// parameter toward its function.
  func owner(_ id: Int32) -> Int32 {
    var current = id
    var steps = 0
    while steps < 8 {
      steps += 1
      let accessorOwner = accessorOwners[Int(current)]
      if accessorOwner >= 0 {
        current = accessorOwner
        continue
      }
      if kinds[Int(current)] == .parameter, parents[Int(current)] >= 0 {
        current = parents[Int(current)]
        continue
      }
      break
    }
    return current
  }

  /// The type a member belongs to: its parent, or the type an extension parent extends.
  func nominal(_ id: Int32) -> Int32 {
    let parent = parents[Int(owner(id))]
    guard parent >= 0 else { return -1 }
    if kinds[Int(parent)] == .extension {
      return extendedTypes[Int(parent)]
    }
    return parent
  }
}
