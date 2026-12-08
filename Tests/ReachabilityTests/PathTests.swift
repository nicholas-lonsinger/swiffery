import Foundation
import Testing

@testable import IndexStoreReader
@testable import Reachability

struct PathTests {
    @Test(arguments: [
        ("Sources/*.swift", "Sources/App.swift", true),
        ("Sources/*.swift", "Sources/App/App.swift", false),
        ("Sources/**.swift", "Sources/App/App.swift", true),
        ("**/Generated/*.swift", "Generated/Model.swift", true),
        ("**/Generated/*.swift", "Sources/App/Generated/Model.swift", true),
        ("Sources/A?p.swift", "Sources/App.swift", true),
        ("Sources/A?p.swift", "Sources/A/p.swift", false),
        ("Sources/App", "Sources/App/Model.swift", true),
        ("Sources/App", "Sources/AppKit/Model.swift", false),
        ("*.pb.swift", "Sources/wire.pb.swift", false),
        ("./Sources/App/**", "Sources/App/Model.swift", true),
        ("Sources/App/", "Sources/App/Model.swift", true),
        ("Sources/App/", "Sources/AppKit/Model.swift", false),
    ])
    func aGlobMatchesRootRelativePaths(pattern: String, path: String, matches: Bool) throws {
        let tree = try SourceTree(root: FileManager.default.temporaryDirectory.fileSystemPath)
        #expect(try Glob(pattern, in: tree).matches(path) == matches)
    }

    @Test(arguments: [
        ("Sources/App/**", "Sources/App/Model.swift", true),
        ("Sources/App", "Sources/App/Model.swift", true),
        ("Sources/*.swift", "Sources/App.swift", true),
        ("Sources/*.swift", "Sources/App/Model.swift", false),
    ])
    func anAbsoluteGlobUnderTheRootMatchesRootRelativePaths(pattern: String, path: String, matches: Bool) throws {
        let root = FileManager.default.temporaryDirectory
        let tree = try SourceTree(root: root.fileSystemPath)
        let absolute = root.fileSystemPath + "/" + pattern
        #expect(try Glob(absolute, in: tree).matches(path) == matches)
        #expect(throws: ScanError.self) {
            try Glob(root.deletingLastPathComponent().fileSystemPath + "/Elsewhere/" + pattern, in: tree)
        }
    }

    @Test(arguments: [
        ("Sources/App/App.swift", "Sources/App/App.swift"),
        (".build/checkouts/Package/Sources/Package.swift", nil),
        ("DerivedData/SourcePackages/checkouts/Package/Package.swift", nil),
        ("DerivedData/Build/Intermediates.noindex/App.build/DerivedSources/Assets.swift", nil),
        ("Tools/Builder.build/Builder.swift", "Tools/Builder.build/Builder.swift"),
        ("Catalog/Build/Products/Shelf.swift", "Catalog/Build/Products/Shelf.swift"),
    ] as [(String, String?)])
    func firstPartyFilesAreThoseNoBuildDirectoryHolds(path: String, firstPartyPath: String?) throws {
        let root = try temporaryRoot(holding: [path])
        defer {
            try? FileManager.default.removeItem(at: root)
        }
        let tree = try SourceTree(root: root.fileSystemPath)
        #expect(try tree.firstPartyPath(of: root.appendingPathComponent(path).fileSystemPath) == firstPartyPath)
        let outside = root.deletingLastPathComponent().appendingPathComponent("Other.swift")
        #expect(try tree.firstPartyPath(of: outside.fileSystemPath) == nil)
    }

    /// `scratch` holds a cache directory tag, as SwiftPM's scratch directory does whatever its name, and `notes` a file
    /// of the tag's name without its signature.
    @Test func aDirectoryTaggedAsACacheHoldsNoFirstPartyFile() throws {
        let root = try temporaryRoot(holding: ["scratch/debug/runner.swift", "notes/CACHEDIR.TAG", "notes/Notes.swift"])
        defer {
            try? FileManager.default.removeItem(at: root)
        }
        try Data("Signature: 8a477f597d28d172789f06886806bc55\n# A cache directory tag.\n".utf8).write(
            to: root.appendingPathComponent("scratch/CACHEDIR.TAG"))
        let tree = try SourceTree(root: root.fileSystemPath)
        let runner = root.appendingPathComponent("scratch/debug/runner.swift")
        #expect(try tree.firstPartyPath(of: runner.fileSystemPath) == nil)
        let notes = root.appendingPathComponent("notes/Notes.swift")
        #expect(try tree.firstPartyPath(of: notes.fileSystemPath) == "notes/Notes.swift")
        #expect(SwiftFiles.found(in: tree.walk(compiled: []), compiled: []) == ["notes/Notes.swift": false])
    }

    /// The root is a checkout; `.claude/worktrees/old` is another no compiled file is in, and `Vendor/Module` one
    /// that a compiled file is in.
    @Test func theResourceFilesReadAreThoseOfTheRootsCheckoutAndOfCheckoutsItCompiles() throws {
        let root = try temporaryRoot(holding: [
            ".git", "App/Info.plist", "Catalog/Build/Products/Info.plist", ".claude/worktrees/old/.git",
            ".claude/worktrees/old/App/Info.plist", "Vendor/Module/.git/HEAD", "Vendor/Module/Info.plist",
        ])
        defer {
            try? FileManager.default.removeItem(at: root)
        }
        let read = ResourceFile.read(
            try SourceTree(root: root.fileSystemPath).walk(
                compiled: ["App/App.swift", "Vendor/Module/Sources/Module.swift"]))
        #expect(read.map(\.path) == ["App/Info.plist", "Catalog/Build/Products/Info.plist", "Vendor/Module/Info.plist"])
    }

    #if !os(Windows)
    /// `Shared.swift` is a symbolic link to `App/App.swift`, which the store compiled, and `Stale.swift` a file it did
    /// not compile.
    @Test func aSymbolicLinkToASwiftFileIsNoFileOfItsOwn() throws {
        let root = try temporaryRoot(holding: ["App/App.swift", "Stale.swift"])
        defer {
            try? FileManager.default.removeItem(at: root)
        }
        try FileManager.default.createSymbolicLink(
            atPath: root.appendingPathComponent("Shared.swift").fileSystemPath, withDestinationPath: "App/App.swift")
        let compiled = ["App/App.swift"]
        let walked = try SourceTree(root: root.fileSystemPath).walk(compiled: compiled)
        #expect(SwiftFiles.found(in: walked, compiled: compiled) == ["App/App.swift": true, "Stale.swift": false])
    }
    #endif

    #if canImport(Darwin)
    @Test func aDirectoryXcodeCreatedHoldsNoFirstPartyFile() throws {
        let root = try temporaryRoot(holding: [
            "App/Info.plist", "DerivedData/Build/Products/Debug/App.app/Contents/Info.plist",
            "DerivedData/Build/Products/Debug/Generated.swift",
        ])
        defer {
            try? FileManager.default.removeItem(at: root)
        }
        let products = root.appendingPathComponent("DerivedData/Build/Products")
        let marked = products.withUnsafeFileSystemRepresentation {
            setxattr($0!, "com.apple.xcode.CreatedByBuildSystem", "true", 4, 0, 0)
        }
        try #require(marked == 0)
        let tree = try SourceTree(root: root.fileSystemPath)
        let generated = products.appendingPathComponent("Debug/Generated.swift")
        #expect(try tree.firstPartyPath(of: generated.fileSystemPath) == nil)
        #expect(ResourceFile.read(tree.walk(compiled: [])).map(\.path) == ["App/Info.plist"])
    }
    #endif

    /// A new directory holding an empty file at each of `paths`.
    private func temporaryRoot(holding paths: [String]) throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiffery-paths-\(UUID().uuidString)", isDirectory: true)
        for path in paths {
            let file = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: file)
        }
        return root
    }
}
