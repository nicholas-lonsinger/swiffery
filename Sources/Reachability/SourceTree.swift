import Foundation

/// The checkout a store indexes: which of its files are first-party, and what each is called relative to the root.
///
/// A file is first-party when it lies under the root and no directory between the root and the file is skipped.
/// A directory is skipped when it holds build output: it is named `.build` or `SourcePackages` or has a name ending in
/// `.noindex`, where SwiftPM and Xcode keep package checkouts and generated sources; it holds a cache directory tag, a
/// file `CACHEDIR.TAG` starting with the signature the Cache Directory Tagging Specification defines, as SwiftPM writes
/// in its scratch directory whatever its name; or Xcode's build system created it, as it marks each directory it makes
/// for products and intermediates with the extended attribute `com.apple.xcode.CreatedByBuildSystem`. Elsewhere than
/// macOS no Xcode builds, and no attribute is read.
///
/// A directory that holds a `.git` entry of its own is another checkout, and is skipped too unless a first-party file
/// the store compiled is under it; the root never is. So the rule passes every compiled file it does not leave out as
/// build output, and reaches only the files the scan finds by walking the root: its resource files and the Swift files
/// its store did not compile.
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
                throw ScanError(
                    "whether \(directory.path) holds build output cannot be read: \(error.localizedDescription)")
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

    /// A first-party file the walk of the root found, or an entry there it could not examine.
    enum Entry {
        case file(File)
        /// A directory that could not be listed, or an entry whose attributes could not be read, and why.
        case unexamined(path: String, reason: String)
    }

    struct File {
        /// Relative to the root, its components joined by `/`.
        let path: String
        let url: URL
        let isSymbolicLink: Bool
    }

    /// Every first-party file under the root, a symbolic link to a file included, and every entry there that could
    /// not be examined, its path `.` for the root. A symbolic link to a directory is not followed.
    ///
    /// - Parameter compiled: The first-party files the store compiled, relative to the root.
    func walk(compiled: [String]) -> [Entry] {
        let compiledDirectories = Set(
            compiled.flatMap { path in
                let components = path.split(separator: "/")
                return components.indices.dropFirst().map { components[..<$0].joined(separator: "/") }
            })
        func path(_ components: [String]) -> String {
            components.isEmpty ? "." : components.joined(separator: "/")
        }
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey]
        var walked: [Entry] = []
        var pending = [(directory: URL(fileURLWithPath: root, isDirectory: true), components: [String]())]
        while let (directory, components) = pending.popLast() {
            let entries: [URL]
            do {
                entries = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys)
            } catch {
                let reason = "the directory cannot be listed: \(Self.reason(error))"
                walked.append(.unexamined(path: path(components), reason: reason))
                continue
            }
            if !components.isEmpty, entries.contains(where: { $0.lastPathComponent == ".git" }),
                !compiledDirectories.contains(components.joined(separator: "/"))
            {
                continue
            }
            for entry in entries {
                let child = components + [entry.lastPathComponent]
                do {
                    let values = try entry.resourceValues(forKeys: Set(keys))
                    if values.isDirectory == true, values.isSymbolicLink != true {
                        if try !Self.holdsBuildOutput(entry) {
                            pending.append((entry, child))
                        }
                    } else {
                        walked.append(
                            .file(File(path: path(child), url: entry, isSymbolicLink: values.isSymbolicLink == true)))
                    }
                } catch {
                    let reason = "its attributes cannot be read: \(Self.reason(error))"
                    walked.append(.unexamined(path: path(child), reason: reason))
                }
            }
        }
        return walked
    }

    /// Why a file system call failed, as its error's domain and code: two scans of one checkout on different hosts, or
    /// in different languages, describe one failure alike.
    static func reason(_ error: any Error) -> String {
        let error = error as NSError
        return "error \(error.code) of \(error.domain)"
    }

    /// Whether a directory under the root holds build output.
    ///
    /// - Throws: The error that reading its cache directory tag or its extended attributes gave.
    static func holdsBuildOutput(_ directory: URL) throws -> Bool {
        let name = directory.lastPathComponent
        if name == ".build" || name == "SourcePackages" || name.hasSuffix(".noindex") {
            return true
        }
        let tag = directory.appendingPathComponent("CACHEDIR.TAG")
        if exists(tag) {
            let handle = try FileHandle(forReadingFrom: tag)
            defer {
                try? handle.close()
            }
            let signature = Data("Signature: 8a477f597d28d172789f06886806bc55".utf8)
            if try handle.read(upToCount: signature.count) == signature {
                return true
            }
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
        var existing = URL(fileURLWithPath: path).standardizedFileURL
        var missing: [String] = []
        while existing.pathComponents.count > 1, !exists(existing) {
            missing.insert(existing.lastPathComponent, at: 0)
            existing.deleteLastPathComponent()
        }
        return existing.resolvingSymlinksInPath().pathComponents + missing
    }
}

private func exists(_ url: URL) -> Bool {
    url.withUnsafeFileSystemRepresentation { FileManager.default.fileExists(atPath: String(cString: $0!)) }
}

/// A scan that could not run, and why.
public struct ScanError: Error, CustomStringConvertible {
    public let description: String

    init(_ description: String) {
        self.description = description
    }
}
