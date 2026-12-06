import ArgumentParser
import Foundation
import IndexStore

struct USRs: AsyncParsableCommand {
  static let configuration = CommandConfiguration(
    commandName: "usrs",
    abstract: "One sorted tab-separated line per symbol declared in a non-system record: "
      + "module, USR, kind, name, and the definition's path:line."
  )

  @OptionGroup var options: StoreOptions

  @Option(help: "Print paths under this directory relative to it.")
  var rootDir: String?

  /// Where a symbol is declared: a definition wins over a declaration, then the smallest path and line.
  struct Site {
    let kind: String
    let name: String
    let isDefinition: Bool
    let path: String
    let line: Int

    func isBetter(than other: Site) -> Bool {
      if isDefinition != other.isDefinition { return isDefinition }
      return (path, line) < (other.path, other.line)
    }
  }

  func run() async throws {
    let loaded = try await options.open()
    let root = rootDir.map { Self.slashed($0).trimmingSuffix("/") + "/" }
    let declaring = IndexStoreSymbolRoles([.declaration, .definition])
    /// "module\tusr" → where it is declared.
    var sites: [String: Site] = [:]

    for recordName in loaded.recordNames(user: true) {
      let reference = loaded.records[recordName]!
      guard let file = reference.filePaths.sorted().first else { continue }
      let path = relative(Self.slashed(file), to: root)
      let record = try loaded.store.record(named: recordName)
      record.occurrences.forEach { occurrence in
        guard !occurrence.roles.isDisjoint(with: declaring) else { return .continue }
        let info = SymbolInfo(occurrence.symbol)
        let site = Site(
          kind: info.kindDescription, name: info.name, isDefinition: occurrence.roles.contains(.definition),
          path: path, line: occurrence.position.line
        )
        for module in reference.modules {
          let key = "\(module)\t\(info.usr)"
          if let existing = sites[key], !site.isBetter(than: existing) { continue }
          sites[key] = site
        }
        return .continue
      }
    }

    let lines = sites.map { key, site in "\(key)\t\(site.kind)\t\(site.name)\t\(site.path):\(site.line)" }
    for line in lines.sorted() { print(line) }
  }

  static func slashed(_ path: String) -> String {
    path.replacingOccurrences(of: "\\", with: "/")
  }

  /// `path` without the `root` prefix, compared without case so a drive letter's case doesn't matter.
  private func relative(_ path: String, to root: String?) -> String {
    guard let root, path.count > root.count,
      path.prefix(root.count).lowercased() == root.lowercased()
    else { return path }
    return String(path.dropFirst(root.count))
  }
}

extension String {
  func trimmingSuffix(_ suffix: String) -> String {
    var result = self
    while result.hasSuffix(suffix) { result.removeLast(suffix.count) }
    return result
  }
}
