import Foundation
import IndexStore

/// A unit's dependency, copied out of the store.
struct Dependency: Sendable {
  let kind: IndexStoreUnitDependency.Kind
  let isSystem: Bool
  let name: String
  let filePath: String
}

/// A unit file's header and dependencies, copied out of the store.
struct Unit: Sendable {
  let name: String
  let moduleName: String
  let mainFile: String
  let outputFile: String
  let workingDirectory: String
  let target: String
  let provider: String
  let isSystem: Bool
  let isModule: Bool
  let hasMainFile: Bool
  let isDebug: Bool
  let dependencies: [Dependency]

  func count(of kind: IndexStoreUnitDependency.Kind) -> Int {
    dependencies.count { $0.kind == kind }
  }
}

/// Every unit that names a record, folded together.
struct RecordReference: Sendable {
  let name: String
  var filePaths: Set<String> = []
  var modules: Set<String> = []
  /// True when at least one unit lists the record as a non-system dependency.
  var isUserRecord = false
}

/// An opened store with every unit read.
struct LoadedStore {
  let path: String
  let library: String
  let store: IndexStore
  /// Sorted by unit name.
  let units: [Unit]
  /// Records named by any unit, keyed by record name.
  let records: [String: RecordReference]

  static func open(path: String, library: String?) async throws -> LoadedStore {
    let libraryURL = try library.map { URL(fileURLWithPath: $0) } ?? LibraryLocator.defaultLibrary()
    let indexStoreLibrary = try await IndexStoreLibrary.at(dylibPath: libraryURL)
    let store = try indexStoreLibrary.indexStore(at: URL(fileURLWithPath: path))

    let unitNames = store.unitNames(sorted: true).map { $0.string }
    var units: [Unit] = []
    units.reserveCapacity(unitNames.count)
    var records: [String: RecordReference] = [:]
    for unitName in unitNames {
      let reader = try store.unit(named: unitName)
      let dependencies = reader.dependencies.map { dependency in
        Dependency(
          kind: dependency.kind,
          isSystem: dependency.isSystem,
          name: dependency.name.string,
          filePath: dependency.filePath.string
        )
      }
      let unit = Unit(
        name: unitName,
        moduleName: reader.moduleName.string,
        mainFile: reader.mainFile.string,
        outputFile: reader.outputFile.string,
        workingDirectory: reader.workingDirectory.string,
        target: reader.target.string,
        provider: "\(reader.providerIdentifier.string) \(reader.providerVersion.string)",
        isSystem: reader.isSystemUnit,
        isModule: reader.isModuleUnit,
        hasMainFile: reader.hasMainFile,
        isDebug: reader.isDebugCompilation,
        dependencies: dependencies
      )
      units.append(unit)
      for dependency in dependencies where dependency.kind == .record {
        records[dependency.name, default: RecordReference(name: dependency.name)].fold(dependency, from: unit)
      }
    }
    return LoadedStore(path: path, library: libraryURL.path, store: store, units: units, records: records)
  }

  /// Record names in a stable order.
  func recordNames(user: Bool) -> [String] {
    records.values.filter { $0.isUserRecord == user }.map(\.name).sorted()
  }
}

extension RecordReference {
  fileprivate mutating func fold(_ dependency: Dependency, from unit: Unit) {
    filePaths.insert(dependency.filePath)
    modules.insert(unit.moduleName)
    if !dependency.isSystem { isUserRecord = true }
  }
}

/// A symbol's identity and classification, copied out of the store.
struct SymbolInfo: Hashable, Sendable {
  let usr: String
  let name: String
  let kind: IndexStoreSymbol.Kind
  let subKind: IndexStoreSymbol.SubKind
  let language: UInt8
  let properties: UInt64

  init(_ symbol: borrowing IndexStoreSymbol) {
    usr = symbol.usr.string
    name = symbol.name.string
    kind = symbol.kind
    subKind = symbol.subKind
    language = symbol.language.rawValue
    properties = symbol.properties.rawValue
  }

  var kindDescription: String {
    subKind == .none ? kind.description : "\(kind)/\(subKindDescription)"
  }

  /// The wrapper's C shim predates these values of upstream `indexstore.h` (API minor version 16).
  private var subKindDescription: String {
    switch subKind.rawValue {
    case 1016: "swiftAccessorInit"
    case 1017: "swiftAccessorBorrow"
    case 1018: "swiftAccessorMutate"
    default: subKind.description
    }
  }

  var languageDescription: String {
    switch IndexStoreLanguage(rawValue: language) {
    case .c: "c"
    case .objectiveC: "objc"
    case .cxx: "c++"
    case .swift: "swift"
    default: "language(\(language))"
    }
  }

  var propertiesDescription: String {
    let description = IndexStoreSymbol.Properties(rawValue: properties).description
    return description.isEmpty ? "-" : description
  }
}

enum Roles {
  private static let named: [(IndexStoreSymbolRoles, String)] = [
    (.declaration, "declaration"),
    (.definition, "definition"),
    (.reference, "reference"),
    (.read, "read"),
    (.write, "write"),
    (.call, "call"),
    (.dynamic, "dynamic"),
    (.addressOf, "addressOf"),
    (.implicit, "implicit"),
    (.undefinition, "undefinition"),
    (.childOf, "childOf"),
    (.baseOf, "baseOf"),
    (.overrideOf, "overrideOf"),
    (.receivedBy, "receivedBy"),
    (.calledBy, "calledBy"),
    (.extendedBy, "extendedBy"),
    (.accessorOf, "accessorOf"),
    (.containedBy, "containedBy"),
    (.ibTypeOf, "ibTypeOf"),
    (.specializationOf, "specializationOf"),
    // Upstream `INDEXSTORE_SYMBOL_ROLE_NAMEREFERENCE`, which the wrapper's C shim predates.
    (IndexStoreSymbolRoles(rawValue: 1 << 20), "nameReference"),
  ]

  /// The name of one role bit; bits the wrapper has no constant for read `bit<N>`.
  static func name(ofBit bit: Int) -> String {
    let value = UInt64(1) << UInt64(bit)
    return named.first { $0.0.rawValue == value }?.1 ?? "bit\(bit)"
  }

  /// Every set bit, low to high, by name.
  static func describe(_ rawValue: UInt64) -> String {
    guard rawValue != 0 else { return "-" }
    return (0..<64).filter { rawValue & (UInt64(1) << UInt64($0)) != 0 }.map(name(ofBit:)).joined(separator: ",")
  }
}
