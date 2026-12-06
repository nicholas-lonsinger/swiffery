import Foundation

/// A kind of resource file whose text can name a class the system instantiates.
public enum ResourceFormat: String, Sendable, CaseIterable {
    /// An AppleScript scripting definition.
    case scriptingDefinition = "sdef"
    /// A property list, XML, binary or old-style: `Info.plist` and every other `.plist`.
    case propertyList = "plist"
    /// An Xcode build configuration file.
    case buildConfiguration = "xcconfig"
    /// An Xcode project's `project.pbxproj`.
    case xcodeProject = "pbxproj"

    /// The format a file of this name holds, from its extension in any letter case; `nil` for any other file.
    public init?(fileName: String) {
        guard let dot = fileName.lastIndex(of: "."), dot != fileName.startIndex else { return nil }
        self.init(rawValue: fileName[fileName.index(after: dot)...].lowercased())
    }

    /// Every class reference in a file of this format, sorted by line, then name.
    ///
    /// Throws when `contents` is not well-formed in the format, or when a value that names a class, or one on the
    /// path to it, has another type.
    public func classReferences(in contents: Data) throws(ResourceError) -> [ClassReference] {
        let references: [ClassReference] =
            switch self {
            case .scriptingDefinition: try ClassReference.inScriptingDefinition(contents)
            case .propertyList: try ClassReference.inPropertyList(contents)
            case .buildConfiguration: try ClassReference.inBuildConfiguration(contents)
            case .xcodeProject: try ClassReference.inXcodeProject(contents)
            }
        return references.sorted {
            ($0.line ?? 0, $0.name.description, $0.origin.description) < (
                $1.line ?? 0, $1.name.description, $1.origin.description
            )
        }
    }
}

/// A place in a resource file that names a class for the system to look up at run time.
public struct ClassReference: Sendable, Hashable {
    public let name: ClassName
    /// The 1-based line of the value, or for an XML element the line its start tag ends on; `nil` in a binary
    /// property list.
    public let line: Int?
    public let origin: Origin

    public init(name: ClassName, line: Int?, origin: Origin) {
        self.name = name
        self.line = line
        self.origin = origin
    }

    public enum Origin: Sendable, Hashable, CustomStringConvertible {
        /// A `cocoa` element's `class` attribute, the `cocoa` element written inside the scripting-definition
        /// element named here, such as `class`, `command` or `value-type`.
        case scriptingDefinition(element: String)
        /// A value at this key path in a property list.
        case propertyList(InfoPlistKey)
        /// An assignment to the build setting from which Xcode writes this top-level key into the Info.plist it
        /// generates. Every assignment counts, conditional ones and those a later one overrides included.
        case buildSetting(InfoPlistKey)

        public var description: String {
            switch self {
            case .scriptingDefinition(let element): "<\(element)> in a scripting definition"
            case .propertyList(let key): key.description
            case .buildSetting(let key): "INFOPLIST_KEY_\(key)"
            }
        }
    }
}

/// A class name as the Objective-C runtime looks it up, from a value as written.
public enum ClassName: Sendable, Hashable, CustomStringConvertible {
    /// A value with no `$` and no `.` between two names, looked up as written: the name of an Objective-C class, or
    /// the name `@objc(Name)` gives a Swift class.
    case runtime(String)
    /// A value `Module.Name` with one `.`: the Swift class named `name` at the top level of `module`.
    case qualified(module: Module, name: String)
    /// A value kept as written because no declaration can be matched to it: it refers to a build setting other than
    /// the product module name, which only a build can resolve, or it has more than one `.`, for which the runtime
    /// finds no class.
    case unresolved(String)

    public enum Module: Sendable, Hashable {
        /// `$(PRODUCT_MODULE_NAME)` or `${PRODUCT_MODULE_NAME}`: the module of the target the file is built for.
        case product
        case named(String)
    }

    /// The name a written value gives; `nil` for an empty value, which names no class.
    init?(written: String) {
        guard !written.isEmpty else { return nil }
        if let prefix = ["$(PRODUCT_MODULE_NAME).", "${PRODUCT_MODULE_NAME}."].first(where: written.hasPrefix) {
            let name = written.dropFirst(prefix.count)
            self =
                name.isEmpty || name.contains(where: { $0 == "$" || $0 == "." })
                ? .unresolved(written) : .qualified(module: .product, name: String(name))
            return
        }
        let parts = written.split(separator: ".", omittingEmptySubsequences: false)
        if written.contains("$") || parts.count > 2 {
            self = .unresolved(written)
        } else if parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty {
            self = .qualified(module: .named(String(parts[0])), name: String(parts[1]))
        } else {
            self = .runtime(written)
        }
    }

    /// The name written back as a value would spell it.
    public var description: String {
        switch self {
        case .runtime(let name): name
        case .qualified(.product, let name): "$(PRODUCT_MODULE_NAME).\(name)"
        case .qualified(.named(let module), let name): "\(module).\(name)"
        case .unresolved(let written): written
        }
    }
}

/// Where an Info.plist holds a string that names a class the system instantiates: a path from the root dictionary.
public struct InfoPlistKey: Sendable, Hashable, CustomStringConvertible, ExpressibleByArrayLiteral {
    public let path: [Step]

    public enum Step: Sendable, Hashable, ExpressibleByStringLiteral {
        /// The value of this key in a dictionary. At the top level it also matches the key with the `-platform` and
        /// `~device` qualifiers that [Managing your app's information property list](https://developer.apple.com/documentation/bundleresources/managing-your-app-s-information-property-list)
        /// lists; the page does not say the qualifiers apply to nested keys.
        case key(String)
        /// Every element of an array.
        case anyElement
        /// Every value of a dictionary.
        case anyValue

        public init(stringLiteral key: String) {
            self = .key(key)
        }
    }

    public init(arrayLiteral path: Step...) {
        self.path = path
    }

    /// Every path the property list reader looks for.
    public static let classNaming: [InfoPlistKey] = [
        ["NSPrincipalClass"],
        ["CLKComplicationPrincipalClass"],
        ["WKExtensionDelegateClassName"],
        ["InputMethodServerControllerClass"],
        ["InputMethodServerDelegateClass"],
        ["InputMethodServerPreferencesWindowControllerClass"],
        ["NSExtension", "NSExtensionPrincipalClass"],
        ["NSExtension", "ProExtensionPrincipalClass"],
        ["NSExtension", "ProExtensionPrincipalViewControllerClass"],
        ["NSExtension", "NSExtensionAttributes", "XCSourceEditorExtensionPrincipalClass"],
        [
            "NSExtension", "NSExtensionAttributes", "XCSourceEditorCommandDefinitions", .anyElement,
            "XCSourceEditorCommandClassName",
        ],
        ["EXAppExtensionAttributes", "EXPrincipalClass"],
        ["NetworkExtension", "NEProviderClasses", .anyValue],
        ["UIApplicationSceneManifest", "UISceneConfigurations", .anyValue, .anyElement, "UISceneDelegateClassName"],
        ["UIApplicationSceneManifest", "UISceneConfigurations", .anyValue, .anyElement, "UISceneClassName"],
        ["CFBundleDocumentTypes", .anyElement, "NSDocumentClass"],
        ["CFBundleDocumentTypes", .anyElement, "UIDocumentClass"],
    ]

    /// The top-level keys Xcode writes into a generated Info.plist from the `INFOPLIST_KEY_` build setting of the
    /// same name.
    static let fromBuildSettings: [InfoPlistKey] = [
        ["NSPrincipalClass"], ["CLKComplicationPrincipalClass"], ["WKExtensionDelegateClassName"],
    ]

    /// The path's keys joined by ` › `, with `[]` for any element and `*` for any value.
    public var description: String {
        path.map {
            switch $0 {
            case .key(let key): key
            case .anyElement: "[]"
            case .anyValue: "*"
            }
        }.joined(separator: " › ")
    }
}

/// Why a resource file could not be read.
public struct ResourceError: Error, Sendable, Equatable, CustomStringConvertible {
    /// The 1-based line the problem was found on, when the format has lines and the reader knows it.
    public let line: Int?
    public let message: String

    public var description: String { line.map { "line \($0): \(message)" } ?? message }
}

/// The bytes of `contents` past a leading byte order mark; `nil` if they are not UTF-8.
func utf8Text(_ contents: Data) -> ArraySlice<UInt8>? {
    let bytes = Array(contents)
    var iterator = bytes.makeIterator()
    var decoder = UTF8()
    while true {
        switch decoder.decode(&iterator) {
        case .scalarValue: continue
        case .emptyInput: return bytes.starts(with: [0xEF, 0xBB, 0xBF]) ? bytes.dropFirst(3) : bytes[...]
        case .error: return nil
        }
    }
}
