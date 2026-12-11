import Foundation

/// The checkout a store indexes: which of its files are first-party, and what each is called relative to the root.
///
/// A file is first-party when it lies under the root and no directory between the root and the file is skipped.
/// A directory is skipped when it holds build output: it is named `.build` or `SourcePackages` or has a name ending in
/// `.noindex`, where SwiftPM and Xcode keep package checkouts and generated sources (SwiftPM before 6.4 tags no scratch
/// directory); it holds a cache directory tag, a regular file `CACHEDIR.TAG` starting with the signature the Cache
/// Directory Tagging Specification defines, as SwiftPM 6.4 and later write in the scratch directory whatever its name;
/// it holds the `info.plist` Xcode writes at the top of a derived-data folder, whose logs and test results its build
/// system does not mark; or Xcode's build system created it, as it marks each directory it makes for products and
/// intermediates with the extended attribute `com.apple.xcode.CreatedByBuildSystem`. Elsewhere than macOS no Xcode
/// builds, and no attribute is read.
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
        /// Whether the entry is a symbolic link to a regular file, not the regular file itself.
        let isSymbolicLink: Bool
    }

    /// Every first-party regular file under the root whose name `isKept` takes, a symbolic link to one included, and
    /// every entry there that could not be examined, its path `.` for the root. A symbolic link to a directory is not
    /// followed, and no other kind of file — a pipe, a socket, a device — is a file the walk finds.
    ///
    /// - Parameter compiled: The first-party files the store compiled, relative to the root.
    func walk(compiled: [String], keeping isKept: (String) -> Bool) -> [Entry] {
        let compiledDirectories = Set(
            compiled.flatMap { path in
                let components = path.split(separator: "/")
                return components.indices.dropFirst().map { components[..<$0].joined(separator: "/") }
            })
        func path(_ components: [String]) -> String {
            components.isEmpty ? "." : components.joined(separator: "/")
        }
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
        var walked: [Entry] = []
        var pending = [(directory: URL(fileURLWithPath: root, isDirectory: true), components: [String]())]
        while let (directory, components) = pending.popLast() {
            let entries: [URL]
            do {
                entries = try FileManager.default.contentsOfDirectory(
                    at: directory, includingPropertiesForKeys: Array(keys))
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
                let name = entry.lastPathComponent
                let child = components + [name]
                do {
                    let values = try entry.resourceValues(forKeys: keys)
                    if values.isDirectory == true, values.isSymbolicLink != true {
                        if try !Self.holdsBuildOutput(entry) {
                            pending.append((entry, child))
                        }
                    } else if isKept(name), values.isRegularFile == true {
                        walked.append(.file(File(path: path(child), url: entry, isSymbolicLink: false)))
                    } else if isKept(name), values.isSymbolicLink == true, try Self.leadsToRegularFile(entry) {
                        walked.append(.file(File(path: path(child), url: entry, isSymbolicLink: true)))
                    }
                } catch {
                    let reason = "its attributes cannot be read: \(Self.reason(error))"
                    walked.append(.unexamined(path: path(child), reason: reason))
                }
            }
        }
        return walked
    }

    /// Whether a symbolic link leads to a regular file; one that leads nowhere does not.
    private static func leadsToRegularFile(_ link: URL) throws -> Bool {
        let target = link.resolvingSymlinksInPath()
        return try exists(link) && target.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
    }

    /// Why a file system call failed, as its error's domain and code: two scans of one checkout on different hosts, or
    /// in different languages, describe one failure alike.
    static func reason(_ error: any Error) -> String {
        let error = error as NSError
        return "error \(error.code) of \(error.domain)"
    }

    /// Whether a directory under the root holds build output.
    ///
    /// - Throws: The POSIX error that reading its extended attributes gave.
    static func holdsBuildOutput(_ directory: URL) throws -> Bool {
        let name = directory.lastPathComponent
        if name == ".build" || name == "SourcePackages" || name.hasSuffix(".noindex")
            || holdsCacheDirectoryTag(directory) || holdsDerivedDataRecord(directory)
        {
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

    /// Whether the directory holds a regular file `CACHEDIR.TAG` starting with the signature the Cache Directory
    /// Tagging Specification defines; any other entry of that name, or one that cannot be read, is no tag.
    private static func holdsCacheDirectoryTag(_ directory: URL) -> Bool {
        let tag = directory.appendingPathComponent("CACHEDIR.TAG")
        guard (try? tag.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
            let handle = try? FileHandle(forReadingFrom: tag)
        else {
            return false
        }
        defer {
            try? handle.close()
        }
        let signature = Data("Signature: 8a477f597d28d172789f06886806bc55".utf8)
        return (try? handle.read(upToCount: signature.count)) == signature
    }

    /// Whether the directory holds a regular file `info.plist` that is a property list dictionary whose
    /// `WorkspacePath` is a string and whose `LastAccessedDate` is a date: the record Xcode writes at the top of each
    /// derived-data folder, its default one or one `-derivedDataPath` names, and rewrites on every build. Any other
    /// file of that name, or one that cannot be read, is no record.
    private static func holdsDerivedDataRecord(_ directory: URL) -> Bool {
        let record = directory.appendingPathComponent("info.plist")
        guard (try? record.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
            let data = try? Data(contentsOf: record),
            let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
            let dictionary = plist as? [String: Any]
        else {
            return false
        }
        return dictionary["WorkspacePath"] is String && dictionary["LastAccessedDate"] is Date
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
