import Foundation
import IndexStore

/// Diagnostics for the analyses a scanner offers besides reachability, each read from the same graph.
enum Analyses {
  /// Written parameters no reference occurrence names, by what the function they belong to is.
  static func parameters(_ graph: Graph, bases: (Int32) -> [Int32]) -> [String] {
    var tally: [String: Int] = [:]
    var lines: [String] = []
    for id in 0..<Int32(graph.count) where graph.kinds[Int(id)] == .parameter && graph.isDefined(id) {
      let index = Int(id)
      guard !graph.implicitOnly[index], graph.names[index] != "_" else { continue }
      let isLocal = IndexStoreSymbol.Properties(rawValue: graph.properties[index]).contains(.local)
      tally["written parameters, \(isLocal ? "local" : "not local")", default: 0] += 1
      if isLocal, graph.referenceCounts[index] > 0 { tally["local parameters with a reference", default: 0] += 1 }
      guard graph.referenceCounts[index] == 0 else { continue }
      guard !isLocal else {
        tally["unreferenced, local (the index records no reference to a local)", default: 0] += 1
        continue
      }
      let function = graph.parents[index]
      let reason: String
      if function < 0 {
        reason = "no function"
      } else if graph.kinds[Int(function)] == .enumConstant {
        reason = "an enum case's associated value label"
      } else if graph.implicitOnly[Int(function)] {
        reason = "of a synthesized or macro-expanded function"
      } else if graph.parents[Int(function)] >= 0, graph.kinds[Int(graph.parents[Int(function)])] == .protocol {
        reason = "of a protocol requirement (no body)"
      } else if !bases(function).isEmpty {
        reason = "of an override or witness"
      } else if graph.usrs[Int(function)].hasPrefix("c:") {
        reason = "of an @objc function"
      } else if graph.accessorOwners[Int(function)] >= 0 {
        reason = "of an accessor"
      } else {
        reason = "candidate, of a \(SymbolKindText(kind: graph.kinds[Int(function)], subKind: graph.subKinds[Int(function)]))"
        let location = graph.definitions[index].min()!
        lines.append(
          "\(graph.files[Int(location.file)]):\(location.line):\(location.column)\tparameter \(graph.names[index])"
            + "\tof \(graph.names[Int(function)])"
        )
      }
      tally["unreferenced, \(reason)", default: 0] += 1
    }
    return tally.sorted { $0.key < $1.key }.map { "# \($0.key)\t\($0.value)" } + Set(lines).sorted()
  }

  /// Stored properties by the roles of the references to them and their accessors.
  static func propertyRoles(_ graph: Graph, reached: [Bool]) -> [String] {
    var accessors: [Int32: [Int32]] = [:]
    var hasWrittenAccessor = Set<Int32>()
    for id in 0..<Int32(graph.count) where graph.accessorOwners[Int(id)] >= 0 {
      accessors[graph.accessorOwners[Int(id)], default: []].append(id)
      if graph.isDefined(id), !graph.implicitOnly[Int(id)] { hasWrittenAccessor.insert(graph.accessorOwners[Int(id)]) }
    }
    let propertyKinds: Set<IndexStoreSymbol.Kind> = [.instanceProperty, .staticProperty, .classProperty, .variable]
    var tally: [String: Int] = [:]
    var lines: [String] = []
    for id in 0..<Int32(graph.count) where propertyKinds.contains(graph.kinds[Int(id)]) && graph.isDefined(id) {
      let index = Int(id)
      guard !graph.implicitOnly[index], graph.subKinds[index] != .swiftSubscript, !graph.names[index].hasPrefix("$")
      else { continue }
      guard !hasWrittenAccessor.contains(id) else {
        tally["computed (a written accessor)", default: 0] += 1
        continue
      }
      let reads = Int(graph.readCounts[index])
      let writes = Int(graph.writeCounts[index])
      let both = Int(graph.readWriteCounts[index])
      let neither = Int(graph.neitherCounts[index])
      var accessorCalls: [String: Int] = [:]
      for accessor in accessors[id] ?? [] {
        let kind = SymbolKindText(kind: graph.kinds[Int(accessor)], subKind: graph.subKinds[Int(accessor)]).description
        accessorCalls[kind.split(separator: "/").last.map(String.init) ?? kind, default: 0]
          += Int(graph.referenceCounts[Int(accessor)])
      }
      let shape: String
      switch (reads > 0, writes > 0) {
      case (true, _): shape = "read"
      case (false, true): shape = "written, never read"
      case (false, false): shape = graph.referenceCounts[index] > 0 ? "referenced with neither role" : "unreferenced"
      }
      tally["stored, \(shape)\(reached[Int(graph.owner(id))] ? "" : " (unreachable)")", default: 0] += 1
      if both > 0 { tally["stored, with a read-and-write occurrence", default: 0] += 1 }
      if shape != "read", reached[Int(graph.owner(id))] {
        let location = graph.definitions[index].min()!
        let calls = accessorCalls.filter { $0.value > 0 }.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
        lines.append(
          "\(graph.files[Int(location.file)]):\(location.line):\(location.column)\t\(shape)\t\(graph.names[index])"
            + "\treads=\(reads) writes=\(writes) both=\(both) neither=\(neither) accessor-calls[\(calls.joined(separator: ","))]"
        )
      }
    }
    return tally.sorted { $0.key < $1.key }.map { "# \($0.key)\t\($0.value)" } + Set(lines).sorted()
  }

  /// Each import of a file whose module defines none of the symbols the file references.
  ///
  /// `definers` maps a USR the first-party records reference to the modules whose records define it.
  static func imports(_ graph: Graph, definers: [String: Set<String>], firstPartyModules: Set<String>) -> [String] {
    var tally: [String: Int] = [:]
    var lines: [String] = []
    for (file, fileImports) in graph.imports {
      var used: Set<String> = []
      var undefined: [String] = []
      for symbol in graph.referencedByFile[file] ?? [] where graph.kinds[Int(symbol)] != .module {
        if let modules = definers[graph.usrs[Int(symbol)]] {
          used.formUnion(modules)
        } else {
          undefined.append(graph.usrs[Int(symbol)])
        }
      }
      if !undefined.isEmpty { tally["files referencing a USR no record defines", default: 0] += 1 }
      for (module, location) in fileImports {
        let name = graph.names[Int(module)]
        let firstParty = firstPartyModules.contains(name)
        let scope = firstParty ? "first-party" : "other"
        tally["imports of \(scope) modules", default: 0] += 1
        guard !used.contains(name) else { continue }
        tally["imports of \(scope) modules defining nothing the file references", default: 0] += 1
        if firstParty {
          let mentioning = undefined.filter { $0.contains(name) }.sorted()
          lines.append(
            "\(graph.files[Int(file)]):\(location.line):\(location.column)\timport \(name)"
              + (mentioning.isEmpty ? "" : "\tundefined USRs naming it: \(mentioning.count), e.g. \(mentioning[0])")
          )
        }
      }
    }
    return tally.sorted { $0.key < $1.key }.map { "# \($0.key)\t\($0.value)" } + Set(lines).sorted()
  }

  /// USR → modules whose records define it, for the USRs the graph holds, read from every record in the store.
  static func definers(of graph: Graph, loaded: LoadedStore) throws -> [String: Set<String>] {
    var definers: [String: Set<String>] = [:]
    for id in 0..<Int32(graph.count) where graph.isDefined(id) {
      for module in graph.definingModules[Int(id)] {
        for name in graph.modules[Int(module)].split(separator: ",") {
          definers[graph.usrs[Int(id)], default: []].insert(String(name))
        }
      }
    }
    let declaring = IndexStoreSymbolRoles([.declaration, .definition])
    for name in loaded.records.keys.sorted() {
      let modules = loaded.records[name]!.modules
      let record = try loaded.store.record(named: name)
      record.symbols(cache: false).forEach { symbol in
        guard !symbol.roles.isDisjoint(with: declaring) else { return .continue }
        let usr = symbol.usr.string
        guard graph.ids[usr] != nil else { return .continue }
        definers[usr, default: []].formUnion(modules)
        return .continue
      }
    }
    return definers
  }

  /// Declarations by where their uses come from: another production module, only test modules, or their own.
  static func crossModule(_ graph: Graph, testModules: Set<Int32>) -> [String] {
    var fromOther = [Bool](repeating: false, count: graph.count)
    var fromTests = [Bool](repeating: false, count: graph.count)
    for (from, to) in graph.useEdges + graph.baseEdges {
      let target = graph.owner(to)
      let source = graph.owner(from)
      let targetModules = graph.definingModules[Int(target)]
      let sourceModules = graph.definingModules[Int(source)]
      guard !targetModules.isEmpty, !sourceModules.isEmpty, sourceModules.isDisjoint(with: targetModules) else {
        continue
      }
      if sourceModules.isSubset(of: testModules) {
        fromTests[Int(target)] = true
      } else {
        fromOther[Int(target)] = true
      }
    }
    var tally: [String: Int] = [:]
    for id in 0..<Int32(graph.count) where Findings.isReportable(id, in: graph) {
      let index = Int(id)
      let privateUSR = graph.usrs[index].contains("LL")
        && graph.usrs[index].range(of: #"[0-9]+_[0-9A-F]{32}LL"#, options: .regularExpression) != nil
      let use = fromOther[index] ? "used from another module" : fromTests[index] ? "used from test modules only" : "used in its own module only"
      tally["\(privateUSR ? "private discriminator in USR" : "no access marker in USR"), \(use)", default: 0] += 1
    }
    return tally.sorted { $0.key < $1.key }.map { "# \($0.key)\t\($0.value)" }
  }
}

