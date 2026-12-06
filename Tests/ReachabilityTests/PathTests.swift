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
        ("DerivedData/Build/Products/Debug/App.app/Contents/Info.plist", nil),
        ("Products/Info.plist", "Products/Info.plist"),
        ("Build/Info.plist", "Build/Info.plist"),
    ] as [(String, String?)])
    func firstPartyFilesAreThoseNoBuildDirectoryHolds(path: String, firstPartyPath: String?) throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiffery-paths-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: root)
        }
        let file = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: file)
        let tree = try SourceTree(root: root.fileSystemPath)
        #expect(tree.firstPartyPath(of: file.fileSystemPath) == firstPartyPath)
        let outside = root.deletingLastPathComponent().appendingPathComponent("Other.swift")
        #expect(tree.firstPartyPath(of: outside.fileSystemPath) == nil)
    }
}
