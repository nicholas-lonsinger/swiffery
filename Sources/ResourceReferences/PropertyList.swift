import Foundation

/// A value in a property list, with the line it is written on.
struct PropertyNode {
    let value: Value
    /// `nil` in a binary property list.
    let line: Int?

    enum Value {
        case string(String)
        /// Entries in the order written; sorted by key for a binary property list, which keeps no order.
        case dictionary([(key: String, node: PropertyNode)])
        case array([PropertyNode])
        /// A number, Boolean, date or data, named as the XML format names its element.
        case other(String)
    }

    /// The root of a property list in any of its three formats.
    init(propertyList contents: Data) throws(ResourceError) {
        if contents.starts(with: Array("bplist".utf8)) {
            self = try PropertyNode(binary: contents)
        } else if let text = String(data: contents, encoding: .utf8),
            let first = text.first(where: { !$0.isWhitespace && $0 != "\u{FEFF}" }), first != "<"
        {
            var parser = OpenStepParser(text)
            self = try parser.document()
        } else {
            self = try PropertyNode(xmlDocument: MarkupElement(document: contents))
        }
    }

    private init(xmlDocument root: MarkupElement) throws(ResourceError) {
        guard root.name == "plist", root.children.count == 1 else {
            throw ResourceError(line: root.line, message: "the root element is not a <plist> holding one value")
        }
        self = try PropertyNode(xml: root.children[0])
    }

    private init(xml element: MarkupElement) throws(ResourceError) {
        let value: Value
        switch element.name {
        case "string":
            value = .string(element.text)
        case "dict":
            guard element.children.count.isMultiple(of: 2) else {
                throw ResourceError(line: element.line, message: "a <dict> whose last <key> has no value")
            }
            var entries: [(key: String, node: PropertyNode)] = []
            for index in stride(from: 0, to: element.children.count, by: 2) {
                let key = element.children[index]
                guard key.name == "key" else {
                    throw ResourceError(line: key.line, message: "<\(key.name)> where a <dict> needs a <key>")
                }
                entries.append((key.text, try PropertyNode(xml: element.children[index + 1])))
            }
            value = .dictionary(entries)
        case "array":
            var items: [PropertyNode] = []
            for child in element.children { items.append(try PropertyNode(xml: child)) }
            value = .array(items)
        case "integer", "real", "true", "false", "date", "data":
            value = .other(element.name)
        default:
            throw ResourceError(line: element.line, message: "<\(element.name)> is not a property list element")
        }
        self.init(value: value, line: element.line)
    }

    private init(binary contents: Data) throws(ResourceError) {
        let object: Any
        do {
            object = try PropertyListSerialization.propertyList(from: contents, format: nil)
        } catch {
            throw ResourceError(line: nil, message: "malformed binary property list (\((error as NSError).code))")
        }
        self.init(object: object)
    }

    private init(object: Any) {
        let value: Value
        if let string = object as? String {
            value = .string(string)
        } else if let dictionary = object as? [String: Any] {
            value = .dictionary(dictionary.sorted { $0.key < $1.key }.map { ($0.key, PropertyNode(object: $0.value)) })
        } else if let array = object as? [Any] {
            value = .array(array.map(PropertyNode.init(object:)))
        } else {
            value = .other(String(describing: type(of: object)))
        }
        self.init(value: value, line: nil)
    }

    init(value: Value, line: Int?) {
        self.value = value
        self.line = line
    }

    /// The type name a message gives this value.
    var typeName: String {
        switch value {
        case .string: "string"
        case .dictionary: "dictionary"
        case .array: "array"
        case .other(let name): name
        }
    }
}

extension ClassReference {
    /// The values of `InfoPlistKey`'s keys where Info.plist holds them; empty for a property list whose root is not
    /// a dictionary.
    static func inPropertyList(_ root: PropertyNode) throws(ResourceError) -> [ClassReference] {
        guard case .dictionary(let top) = root.value else { return [] }
        var references: [ClassReference] = []
        func name(_ key: InfoPlistKey, _ node: PropertyNode) throws(ResourceError) {
            guard case .string(let written) = node.value else { throw node.mismatch(key.rawValue, expected: "string") }
            if let name = ClassName(written: written) {
                references.append(ClassReference(name: name, line: node.line, origin: .propertyList(key)))
            }
        }
        for (key, node) in top {
            switch unqualified(key) {
            case "NSPrincipalClass": try name(.principalClass, node)
            case "CLKComplicationPrincipalClass": try name(.complicationPrincipalClass, node)
            case "WKExtensionDelegateClassName": try name(.extensionDelegateClassName, node)
            case "NSExtension":
                for (key, node) in try node.entries(of: "NSExtension") {
                    switch key {
                    case "NSExtensionPrincipalClass": try name(.extensionPrincipalClass, node)
                    case "ProExtensionPrincipalClass": try name(.proExtensionPrincipalClass, node)
                    case "ProExtensionPrincipalViewControllerClass":
                        try name(.proExtensionPrincipalViewControllerClass, node)
                    default: break
                    }
                }
            case "UIApplicationSceneManifest":
                for (key, node) in try node.entries(of: "UIApplicationSceneManifest")
                where key == "UISceneConfigurations" {
                    for (role, node) in try node.entries(of: key) {
                        for configuration in try node.items(of: role) {
                            for (key, node) in try configuration.entries(of: "a \(role) configuration") {
                                switch key {
                                case "UISceneDelegateClassName": try name(.sceneDelegateClassName, node)
                                case "UISceneClassName": try name(.sceneClassName, node)
                                default: break
                                }
                            }
                        }
                    }
                }
            case "CFBundleDocumentTypes":
                for type in try node.items(of: "CFBundleDocumentTypes") {
                    for (key, node) in try type.entries(of: "a CFBundleDocumentTypes entry")
                    where key == "NSDocumentClass" {
                        try name(.documentClass, node)
                    }
                }
            default: break
            }
        }
        return references
    }
}

/// A top-level key without the `-platform` and `~device` qualifiers Info.plist allows on it.
///
/// [Managing your app's information property list](https://developer.apple.com/documentation/bundleresources/managing-your-app-s-information-property-list)
/// lists the qualifiers. Nested keys are matched only as written: the page does not say the qualifiers apply to them.
private func unqualified(_ key: String) -> Substring {
    var key = key[...]
    if let tilde = key.lastIndex(of: "~"), devices.contains(key[key.index(after: tilde)...]) {
        key = key[..<tilde]
    }
    if let hyphen = key.lastIndex(of: "-"), platforms.contains(key[key.index(after: hyphen)...]) {
        key = key[..<hyphen]
    }
    return key
}

private let platforms: Set<Substring> = [
    "freebsd", "hpux", "iphoneos", "linux", "macos", "solaris", "tvos", "visionos", "watchos", "windows",
]
private let devices: Set<Substring> = ["appletv", "applevision", "applewatch", "iphone", "ipad", "mac"]

extension PropertyNode {
    func entries(of what: String) throws(ResourceError) -> [(key: String, node: PropertyNode)] {
        guard case .dictionary(let entries) = value else { throw mismatch(what, expected: "dictionary") }
        return entries
    }

    func items(of what: String) throws(ResourceError) -> [PropertyNode] {
        guard case .array(let items) = value else { throw mismatch(what, expected: "array") }
        return items
    }

    func mismatch(_ what: String, expected: String) -> ResourceError {
        ResourceError(line: line, message: "\(what): expected \(expected), found \(typeName)")
    }
}
