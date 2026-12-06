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

    public var fileExtension: String { rawValue }

    /// Every class reference in a file of this format, sorted by line, then name.
    ///
    /// Throws when `contents` is not well-formed in the format, or a key that names a class holds a value of
    /// another type.
    public func classReferences(in contents: Data) throws(ResourceError) -> [ClassReference] {
        let references: [ClassReference] =
            switch self {
            case .scriptingDefinition: try ClassReference.inScriptingDefinition(contents)
            case .propertyList: try ClassReference.inPropertyList(PropertyNode(propertyList: contents))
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
        /// The value of this key in a property list.
        case propertyList(InfoPlistKey)
        /// An assignment to the build setting that Xcode writes as this key into the Info.plist it generates. Every
        /// assignment counts, conditional ones and those a later one overrides included.
        case buildSetting(InfoPlistKey)

        public var description: String {
            switch self {
            case .scriptingDefinition(let element): "<\(element)> in a scripting definition"
            case .propertyList(let key): key.rawValue
            case .buildSetting(let key): "INFOPLIST_KEY_\(key.rawValue)"
            }
        }
    }
}

/// A class name as the Objective-C runtime looks it up, from a value as written.
public enum ClassName: Sendable, Hashable, CustomStringConvertible {
    /// A value with no `$` and no `.` between two names, looked up as written: the name of an Objective-C class, or
    /// the name `@objc(Name)` gives a Swift class.
    case runtime(String)
    /// A value `Module.Name`, split at its first `.`: the Swift class whose unqualified name is `name`, dotted for a
    /// nested class, declared in `module`.
    case qualified(module: Module, name: String)
    /// A value naming a build setting other than the product module name, as written, which only a build can
    /// resolve.
    case unresolved(String)

    public enum Module: Sendable, Hashable {
        /// `$(PRODUCT_MODULE_NAME)` or `${PRODUCT_MODULE_NAME}`: the module of the target the file is built for.
        case product
        case named(String)
    }

    /// The name a written value gives; `nil` for an empty value, which names no class.
    init?(written: String) {
        guard !written.isEmpty else { return nil }
        for prefix in ["$(PRODUCT_MODULE_NAME).", "${PRODUCT_MODULE_NAME}."] where written.hasPrefix(prefix) {
            let name = written.dropFirst(prefix.count)
            if !name.isEmpty && !name.contains("$") {
                self = .qualified(module: .product, name: String(name))
                return
            }
        }
        if written.contains("$") {
            self = .unresolved(written)
        } else if let dot = written.firstIndex(of: "."), dot != written.startIndex,
            written.index(after: dot) != written.endIndex
        {
            self = .qualified(
                module: .named(String(written[..<dot])), name: String(written[written.index(after: dot)...]))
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

/// An Info.plist key whose value names a class the system instantiates.
public enum InfoPlistKey: String, Sendable, CaseIterable {
    /// At the top level.
    case principalClass = "NSPrincipalClass"
    /// In `NSExtension`.
    case extensionPrincipalClass = "NSExtensionPrincipalClass"
    /// In `NSExtension`.
    case proExtensionPrincipalClass = "ProExtensionPrincipalClass"
    /// In `NSExtension`.
    case proExtensionPrincipalViewControllerClass = "ProExtensionPrincipalViewControllerClass"
    /// In each scene configuration of each role in `UIApplicationSceneManifest`'s `UISceneConfigurations`.
    case sceneDelegateClassName = "UISceneDelegateClassName"
    /// In each scene configuration of each role in `UIApplicationSceneManifest`'s `UISceneConfigurations`.
    case sceneClassName = "UISceneClassName"
    /// In each document type of `CFBundleDocumentTypes`.
    case documentClass = "NSDocumentClass"
    /// At the top level.
    case complicationPrincipalClass = "CLKComplicationPrincipalClass"
    /// At the top level.
    case extensionDelegateClassName = "WKExtensionDelegateClassName"

    /// The build setting from which Xcode writes the key into a generated Info.plist, if it has one.
    public var buildSetting: String? {
        switch self {
        case .principalClass, .complicationPrincipalClass, .extensionDelegateClassName: "INFOPLIST_KEY_\(rawValue)"
        default: nil
        }
    }
}

/// Why a resource file could not be read.
public struct ResourceError: Error, Sendable, Equatable, CustomStringConvertible {
    /// The 1-based line the problem was found on, when the format has lines and the reader knows it.
    public let line: Int?
    public let message: String

    public var description: String { line.map { "line \($0): \(message)" } ?? message }
}
