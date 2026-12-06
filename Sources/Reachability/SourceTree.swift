import Foundation

/// The checkout a store indexes: which of its files are first-party, and what each is called relative to the root.
///
/// A file is first-party when it lies under the root and no directory between the root and the file is skipped.
/// A directory is skipped when it holds build output: it is named `.build` or `SourcePackages` or has a name ending in
/// `.noindex`, where SwiftPM and Xcode keep package checkouts and generated sources, or Xcode's build system created
/// it, as it marks each directory it makes for products and intermediates with the extended attribute
/// `com.apple.xcode.CreatedByBuildSystem`. Elsewhere than macOS no Xcode builds, and no attribute is read.
///
/// A directory that holds a `.git` entry of its own is another checkout, and is skipped too unless a first-party file
/// the store compiled is under it; the root never is. So the rule passes every compiled file it does not leave out as
/// build output, and reaches only the files the scan finds by walking the root: its resource files.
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

    /// The path of a compiled file relative to the root, its components joined by `/`, when it is first-party; `nil`
    /// for any other file.
    ///
    /// - Throws: `ScanError` when whether a directory between the root and the file holds build output cannot be read.
    func firstPartyPath(of path: String) throws -> String? {
        guard let relative = relativeComponents(of: path), !relative.isEmpty else {
            return nil
        }
        var directory = URL(fileURLWithPath: root, isDirectory: true)
        for component in relative.dropLast() {
            directory.appendPathComponent(component, isDirectory: true)
            do {
                if try Self.holdsBuildOutput(directory) {
                    return nil
                }
            } catch {
                throw ScanError("the attributes of \(directory.path) cannot be read: \(error.localizedDescription)")
            }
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

    /// Whether a directory under the root holds build output.
    ///
    /// - Throws: The POSIX error that reading its extended attributes gave.
    static func holdsBuildOutput(_ directory: URL) throws -> Bool {
        let name = directory.lastPathComponent
        if name == ".build" || name == "SourcePackages" || name.hasSuffix(".noindex") {
            return true
        }
        #if canImport(Darwin)
        return try directory.withUnsafeFileSystemRepresentation { path in
            if getxattr(path!, "com.apple.xcode.CreatedByBuildSystem", nil, 0, 0, XATTR_NOFOLLOW) >= 0 {
                return true
            }
            let code = errno
            // A store can record a file since deleted, in a directory since deleted or replaced.
            guard [ENOATTR, ENOENT, ENOTDIR].contains(code) else {
                throw NSError(
                    domain: NSPOSIXErrorDomain, code: Int(code),
                    userInfo: [NSLocalizedDescriptionKey: String(cString: strerror(code))])
            }
            return false
        }
        #else
        return false
        #endif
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
