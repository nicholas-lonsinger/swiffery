import Foundation

/// Class names that non-Swift files hand to a runtime that instantiates them by name.
enum ResourceNames {
  /// `cocoa class` in scripting definitions, `NSPrincipalClass` in property lists and in build settings.
  static func classNames(under root: String, excluding excluded: [String]) -> Set<String> {
    var names: Set<String> = []
    guard let walker = FileManager.default.enumerator(atPath: root) else { return names }
    var paths: [String] = []
    while let relative = walker.nextObject() as? String {
      let directoryForm = relative + "/"
      if excluded.contains(where: { directoryForm.hasPrefix($0) }) || directoryForm.hasPrefix(".git/") {
        walker.skipDescendants()
        continue
      }
      paths.append(relative)
    }
    for relative in paths.sorted() {
      let extensionName = (relative as NSString).pathExtension
      guard ["sdef", "plist", "xcconfig"].contains(extensionName) else { continue }
      guard let text = try? String(contentsOfFile: root + relative, encoding: .utf8) else { continue }
      switch extensionName {
      case "sdef":
        names.formUnion(matches(of: #"cocoa class="([A-Za-z_][A-Za-z0-9_]*)""#, in: text))
      case "plist":
        names.formUnion(matches(of: #"<key>NSPrincipalClass</key>\s*<string>(?:[^<]*\.)?([A-Za-z_][A-Za-z0-9_]*)</string>"#, in: text))
      default:
        names.formUnion(matches(of: #"NSPrincipalClass\s*=\s*(?:\S*\.)?([A-Za-z_][A-Za-z0-9_]*)"#, in: text))
      }
    }
    return names
  }

  private static func matches(of pattern: String, in text: String) -> [String] {
    guard let expression = try? NSRegularExpression(pattern: pattern) else {
      assertionFailure("invalid pattern \(pattern)")
      return []
    }
    let range = NSRange(text.startIndex..., in: text)
    return expression.matches(in: text, range: range).compactMap { match in
      Range(match.range(at: 1), in: text).map { String(text[$0]) }
    }
  }
}
