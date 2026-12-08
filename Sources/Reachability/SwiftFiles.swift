import Foundation

/// Which first-party Swift files a store compiled, of those under the root a build could compile.
enum SwiftFiles {
    /// Each Swift file `walked` holds and each of `compiled`, and whether the store compiled it, but a symbolic link,
    /// whose target the walk finds where it lies, and, where the store did not compile it, a package manifest or a
    /// script.
    ///
    /// The package manager compiles a manifest, `Package.swift` or `Package@swift-<version>.swift`, when it loads its
    /// package, and no build compiles it into an index store; `swiftc` accepts a first line starting `#!` only in a
    /// program's main file (`hashbang line is allowed only in the main file`), so such a file no build compiled is a
    /// script, which its interpreter runs.
    ///
    /// - Parameter compiled: The first-party files the store compiled, relative to the root.
    static func found(in walked: [SourceTree.Entry], compiled: [String]) -> [String: Bool] {
        var files = Dictionary(uniqueKeysWithValues: compiled.filter(isSwift).map { ($0, true) })
        for case .file(let file) in walked
        where !file.isSymbolicLink && isSwift(file.path) && files[file.path] == nil
            && !isManifest(file.url.lastPathComponent) && !isScript(file.url)
        {
            files[file.path] = false
        }
        return files
    }

    private static func isSwift(_ path: String) -> Bool {
        path.hasSuffix(".swift")
    }

    private static func isManifest(_ name: String) -> Bool {
        name == "Package.swift" || name.hasPrefix("Package@swift-")
    }

    /// Whether the file starts with `#!`; one that cannot be read does not.
    private static func isScript(_ file: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: file) else {
            return false
        }
        defer {
            try? handle.close()
        }
        return (try? handle.read(upToCount: 2)) == Data("#!".utf8)
    }
}
