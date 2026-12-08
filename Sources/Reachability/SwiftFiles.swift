import Foundation

/// The first-party Swift files under the root a build could compile that a store did not.
enum SwiftFiles {
    /// Each Swift file `walked` holds that is not in `compiled`, but a symbolic link, whose target the walk finds where
    /// it lies, a package manifest and a script.
    ///
    /// The package manager compiles a manifest, `Package.swift` or `Package@swift-<version>.swift`, when it loads its
    /// package, and no build compiles it into an index store; `swiftc` accepts a first line starting `#!`, after a
    /// byte-order mark or none, only in a program's main file (`hashbang line is allowed only in the main file`), so
    /// such a file no build compiled is a script, which its interpreter runs.
    ///
    /// - Parameter compiled: The first-party files the store compiled, relative to the root.
    static func uncompiled(in walked: [SourceTree.Entry], compiled: Set<String>) -> Set<String> {
        var files = Set<String>()
        for case .file(let file) in walked
        where !file.isSymbolicLink && isSwift(file.path) && !compiled.contains(file.path)
            && !isManifest(file.url.lastPathComponent) && !isScript(file.url)
        {
            files.insert(file.path)
        }
        return files
    }

    /// Whether a file of this name or path is Swift source.
    static func isSwift(_ name: String) -> Bool {
        name.hasSuffix(".swift")
    }

    private static func isManifest(_ name: String) -> Bool {
        name == "Package.swift" || name.hasPrefix("Package@swift-")
    }

    /// Whether the file starts with `#!`, after a UTF-8 byte-order mark or none; one that cannot be read does not.
    private static func isScript(_ file: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: file) else {
            return false
        }
        defer {
            try? handle.close()
        }
        guard let start = try? handle.read(upToCount: 5) else {
            return false
        }
        let hashbang = Data("#!".utf8)
        return start.starts(with: hashbang) || start.starts(with: Data([0xEF, 0xBB, 0xBF]) + hashbang)
    }
}
