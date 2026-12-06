import Foundation

extension ClassReference {
    /// Every assignment in an `.xcconfig` to a build setting that writes a class-naming Info.plist key.
    ///
    /// The format is [Adding a build configuration file to your project](https://developer.apple.com/documentation/xcode/adding-a-build-configuration-file-to-your-project).
    /// An `#include` is not followed.
    static func inBuildConfiguration(_ contents: Data) throws(ResourceError) -> [ClassReference] {
        guard let text = String(data: contents, encoding: .utf8) else {
            throw ResourceError(line: nil, message: "not UTF-8 text")
        }
        var references: [ClassReference] = []
        for (offset, written) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let line = offset + 1
            // Xcode ends a line at `//` even inside a value.
            let setting = (written.range(of: "//").map { written[..<$0.lowerBound] } ?? written)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if setting.isEmpty || setting.hasPrefix("#include") { continue }
            guard let (name, rest) = settingName(prefixing: setting[...]),
                case let afterName = rest.drop(while: { $0 == " " || $0 == "\t" }), afterName.first == "="
            else {
                throw ResourceError(line: line, message: "not a build setting assignment")
            }
            if let key = infoPlistKeys[name],
                let className = ClassName(written: afterName.dropFirst().trimmingCharacters(in: .whitespaces))
            {
                references.append(ClassReference(name: className, line: line, origin: .buildSetting(key)))
            }
        }
        return references
    }

    /// Every value in a `buildSettings` dictionary of an Xcode project for a build setting that writes a
    /// class-naming Info.plist key.
    static func inXcodeProject(_ contents: Data) throws(ResourceError) -> [ClassReference] {
        guard let text = String(data: contents, encoding: .utf8) else {
            throw ResourceError(line: nil, message: "not UTF-8 text")
        }
        var references: [ClassReference] = []
        func visit(_ node: PropertyNode) throws(ResourceError) {
            switch node.value {
            case .dictionary(let entries):
                for (key, node) in entries {
                    if key == "buildSettings" {
                        for (setting, node) in try node.entries(of: key) {
                            guard let (name, rest) = settingName(prefixing: setting[...]), rest.isEmpty,
                                let key = infoPlistKeys[name]
                            else { continue }
                            guard case .string(let written) = node.value else {
                                throw node.mismatch(setting, expected: "string")
                            }
                            if let className = ClassName(written: written) {
                                references.append(
                                    ClassReference(name: className, line: node.line, origin: .buildSetting(key)))
                            }
                        }
                    } else {
                        try visit(node)
                    }
                }
            case .array(let items):
                for item in items { try visit(item) }
            case .string, .other:
                break
            }
        }
        var parser = OpenStepParser(text)
        try visit(parser.document())
        return references
    }
}

private let infoPlistKeys: [Substring: InfoPlistKey] = Dictionary(
    uniqueKeysWithValues: InfoPlistKey.allCases.compactMap { key in key.buildSetting.map { (Substring($0), key) } })

/// The name of the build setting `written` starts with, past any `[condition=value]` suffixes, and the text after
/// them; `nil` if it starts with no setting name.
private func settingName(prefixing written: Substring) -> (name: Substring, rest: Substring)? {
    let name = written.prefix { $0 == "_" || ($0.isASCII && ($0.isLetter || $0.isNumber)) }
    guard let first = name.first, !first.isNumber else { return nil }
    var rest = written[name.endIndex...]
    while rest.first == "[" {
        guard let close = rest.firstIndex(of: "]") else { return nil }
        rest = rest[rest.index(after: close)...]
    }
    return (name, rest)
}
