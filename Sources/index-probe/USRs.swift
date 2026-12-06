import ArgumentParser
import Foundation
import IndexStore

struct USRs: AsyncParsableCommand {
  static let configuration = CommandConfiguration(
    commandName: "usrs",
    abstract: "One sorted tab-separated line per symbol declared in a non-system record: "
      + "module, USR, kind, name, and the file and line of its definition (or, lacking one, its declaration)."
  )

  @OptionGroup var options: StoreOptions

  @Option(help: "A directory to print paths under relative to. Paths outside it stay absolute.")
  var rootDir: String?

  private struct Key: Hashable {
    let module: String
    let usr: String
  }

  private struct Declaration {
    let kind: String
    let name: String
    let isDefinition: Bool
    let path: String
    let line: Int

    /// Definitions first, then the earliest location.
    func precedes(_ other: Declaration) -> Bool {
      (isDefinition ? 0 : 1, path, line, kind, name) < (other.isDefinition ? 0 : 1, other.path, other.line, other.kind, other.name)
    }
  }

  func run() async throws {
    let loaded = try await options.open()
    // The compiler records real paths, so a root reached through a symlink (macOS's `/var`) is matched by its real path too.
    let roots = rootDir.map { [$0, realPath($0)].map { $0.hasSuffix("/") ? $0 : $0 + "/" } } ?? []
    var chosen: [Key: Declaration] = [:]

    for recordName in loaded.recordNames(user: true) {
      let reference = loaded.records[recordName]!
      let path = relative(reference.filePaths.sorted().first ?? "", to: roots)
      let record = try loaded.store.record(named: recordName)
      record.occurrences.forEach { occurrence in
        let roles = occurrence.roles
        let isDefinition = roles.contains(.definition)
        guard isDefinition || roles.contains(.declaration) else { return .continue }
        let info = SymbolInfo(occurrence.symbol)
        let declaration = Declaration(
          kind: info.kindDescription, name: info.name, isDefinition: isDefinition, path: path,
          line: occurrence.position.line
        )
        for module in reference.modules {
          let key = Key(module: module, usr: info.usr)
          if let existing = chosen[key], !declaration.precedes(existing) { continue }
          chosen[key] = declaration
        }
        return .continue
      }
    }

    let lines = chosen.map { key, declaration in
      [key.module, key.usr, declaration.kind, declaration.name, "\(declaration.path):\(declaration.line)"]
        .joined(separator: "\t")
    }
    for line in lines.sorted() { print(line) }
  }

  private func relative(_ path: String, to roots: [String]) -> String {
    guard let root = roots.first(where: { path.hasPrefix($0) }) else { return path }
    return String(path.dropFirst(root.count))
  }

  private func realPath(_ path: String) -> String {
    #if os(Windows)
    return path
    #else
    guard let resolved = realpath(path, nil) else { return path }
    defer { free(resolved) }
    return String(cString: resolved)
    #endif
  }
}
