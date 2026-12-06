import Foundation

/// The checkout a store indexes: which of its source files are first-party, and what each is called relative to the
/// root.
///
/// A file is first-party when it lies under the root and no directory between the root and the file holds build
/// output: one named `.build` or `SourcePackages`, one whose name ends in `.noindex`, or a `Products` directory in a
/// `Build` directory. SwiftPM keeps package checkouts, generated sources and products under `.build`; Xcode keeps, in
/// its derived data, package checkouts under `SourcePackages`, generated sources under `Build/Intermediates.noindex`
/// and products, copies of the resource files they bundle among them, under `Build/Products`.
public struct SourceTree: Sendable {
    /// The root, as given.
    let root: String
    private let rootComponents: [String]

    /// - Throws: `ScanError` when `root` is not a directory.
    public init(root: String) throws {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw ScanError("the root \(root) is not a directory")
        }
        self.root = root
        rootComponents = Self.components(of: root)
    }

    /// The path of a first-party file relative to the root, its components joined by `/`; `nil` for any other file.
    func firstPartyPath(of path: String) -> String? {
        guard let relative = relativeComponents(of: path), !relative.isEmpty,
            !relative.indices.dropLast().contains(where: { Self.holdsBuildOutput(relative[...$0]) })
        else {
            return nil
        }
        return relative.joined(separator: "/")
    }

    /// The components of an absolute path under the root, relative to it; `nil` for a path outside the root.
    func relativeComponents(of path: String) -> [String]? {
        let components = Self.components(of: path)
        guard components.starts(with: rootComponents) else {
            return nil
        }
        return Array(components[rootComponents.count...])
    }

    /// Whether the directory these components relative to the root lead to holds build output, apart from what its
    /// ancestors hold.
    static func holdsBuildOutput(_ directory: ArraySlice<String>) -> Bool {
        guard let name = directory.last else {
            return false
        }
        return name == ".build" || name == "SourcePackages" || name.hasSuffix(".noindex")
            || (name == "Products" && directory.dropLast().last == "Build")
    }

    /// The path's components once symbolic links are resolved, so that two spellings of one file compare equal.
    ///
    /// Resolution rewrites only a path that exists (on Windows, it can expand a short name there), so a path is
    /// resolved up to its nearest existing ancestor and the rest kept as written.
    private static func components(of path: String) -> [String] {
        func exists(_ url: URL) -> Bool {
            url.withUnsafeFileSystemRepresentation { FileManager.default.fileExists(atPath: String(cString: $0!)) }
        }
        var existing = URL(fileURLWithPath: path).standardizedFileURL
        var missing: [String] = []
        while existing.pathComponents.count > 1, !exists(existing) {
            missing.insert(existing.lastPathComponent, at: 0)
            existing.deleteLastPathComponent()
        }
        return existing.resolvingSymlinksInPath().pathComponents + missing
    }
}

/// A scan that could not run, and why.
public struct ScanError: Error, CustomStringConvertible {
    public let description: String

    init(_ description: String) {
        self.description = description
    }
}
