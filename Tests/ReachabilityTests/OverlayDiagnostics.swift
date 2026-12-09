// TEMPORARY: prints what the units of small compilations record, on each CI platform. Removed before the PR merges.
import Foundation
import Testing

@testable import IndexStoreReader

struct OverlayDiagnostics {
    @Test func printWhatUnitsRecord() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiffery-diagnostics-\(UUID().uuidString)", isDirectory: true)
        let modules = directory.appendingPathComponent("modules")
        try FileManager.default.createDirectory(at: modules, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let compiler = try Toolchain.swiftcOnPath()
        func write(_ name: String, _ text: String) throws -> String {
            let file = directory.appendingPathComponent(name)
            try text.write(to: file, atomically: true, encoding: .utf8)
            return file.fileSystemPath
        }
        func compile(_ name: String, _ arguments: [String]) throws {
            let objects = directory.appendingPathComponent("objects-\(name)")
            try FileManager.default.createDirectory(at: objects, withIntermediateDirectories: true)
            let result = try Toolchain.run(compiler, arguments, in: objects.fileSystemPath)
            print("DIAG compile \(name): status \(result.status) \(result.status == 0 ? "" : result.failure)")
        }
        let store = directory.appendingPathComponent("store").fileSystemPath
        let pair = try write("Pair.swift", "public let pairValue = 1\n")
        let partner = try write("Partner.swift", "public let partnerValue = 2\n")
        let overlay = try write(
            "Overlay.swift", "@_exported import Pair\nimport Partner\npublic let overlayValue = 3\n")
        for (name, source) in [("Pair", pair), ("Partner", partner)] {
            try compile(name, [
                "-module-name", name, "-parse-as-library", "-emit-module", "-emit-module-path",
                modules.appendingPathComponent("\(name).swiftmodule").fileSystemPath, "-c", source,
            ])
        }
        try compile("_Pair_Partner", [
            "-module-name", "_Pair_Partner", "-parse-as-library", "-I", modules.fileSystemPath, "-emit-module",
            "-emit-module-path", modules.appendingPathComponent("_Pair_Partner.swiftmodule").fileSystemPath, "-c",
            overlay,
        ])
        let declarations = modules.appendingPathComponent("Pair.swiftcrossimport")
        try FileManager.default.createDirectory(at: declarations, withIntermediateDirectories: true)
        try "---\nversion: 1\nmodules:\n  - name: _Pair_Partner\n".write(
            to: declarations.appendingPathComponent("Partner.swiftoverlay"), atomically: true, encoding: .utf8)
        let client = try write(
            "Client.swift",
            "import Pair\nimport Partner\npublic func client() -> Int { pairValue + partnerValue + overlayValue }\n")
        try compile("Client", [
            "-module-name", "Client", "-parse-as-library", "-I", modules.fileSystemPath, "-index-store-path", store,
            "-c", client,
        ])
        let tests = try write(
            "TestFile.swift",
            "import Foundation\nimport Testing\n@Test func value() { #expect(URL(fileURLWithPath: \"/\").path == \"/\") }\n"
        )
        try compile("TestFile", [
            "-module-name", "DiagnosticTests", "-parse-as-library", "-index-store-path", store, "-c", tests,
        ] + FixtureScan.testingArguments())
        let xctests = try write(
            "XCTestFile.swift",
            "import Foundation\nimport XCTest\nfinal class T: XCTestCase { func testValue() { XCTAssertEqual(1, 1) } }\n"
        )
        try compile("XCTestFile", [
            "-module-name", "DiagnosticXCTests", "-parse-as-library", "-index-store-path", store, "-c", xctests,
        ] + FixtureScan.testingArguments())
        print("DIAG testing arguments: \(try FixtureScan.testingArguments())")
        let contents = try IndexStoreLibrary().readStore(at: store, includingSystemRecords: false)
        for unit in contents.units where !unit.isSystem {
            print("DIAG unit module=\(unit.moduleName) main=\(unit.mainFile ?? "-")")
            for dependency in unit.dependencies where dependency.kind == .unit {
                print(
                    "DIAG   module=\(dependency.moduleName) system=\(dependency.isSystem) path=\(dependency.filePath)")
            }
        }
    }
}
