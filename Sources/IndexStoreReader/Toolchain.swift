import Foundation

/// Finds a toolchain's `libIndexStore` by asking its compiler where the toolchain is.
enum Toolchain {
    #if os(Windows)
    static let swiftcName = "swiftc.exe"
    static let pathSeparator: Character = ";"
    #else
    static let swiftcName = "swiftc"
    static let pathSeparator: Character = ":"
    #endif

    /// The first executable `swiftc` in the `PATH` directories.
    static func swiftcOnPath() throws -> String {
        // Windows names the variable `Path`; its environment names are case-insensitive.
        let path = ProcessInfo.processInfo.environment.first { $0.key.uppercased() == "PATH" }?.value ?? ""
        for directory in path.split(separator: pathSeparator) {
            let candidate = URL(fileURLWithPath: String(directory), isDirectory: true)
                .appendingPathComponent(swiftcName).fileSystemPath
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        throw IndexStoreError(
            "could not locate libIndexStore: no \(swiftcName) in any PATH directory (PATH is \"\(path)\"); "
                + "give the library's path, or the swiftc whose toolchain to use")
    }

    /// The path of the `libIndexStore` in `swiftc`'s toolchain, which `swiftc -print-target-info` implies.
    static func indexStoreLibrary(swiftc: String) throws -> String {
        let command = "\(swiftc) -print-target-info"
        let status: Int32
        let output: Data
        do {
            (status, output) = try run(swiftc, ["-print-target-info"])
        } catch {
            throw IndexStoreError(
                "could not locate libIndexStore: could not run \(swiftc) (\(error)); give the library's path")
        }
        guard status == 0 else {
            throw IndexStoreError(
                "could not locate libIndexStore: `\(command)` exited with status \(status); give the library's path")
        }
        let resources: URL
        do {
            let info = try JSONDecoder().decode(TargetInfo.self, from: output)
            resources = URL(fileURLWithPath: info.paths.runtimeResourcePath, isDirectory: true)
        } catch {
            throw IndexStoreError(
                "could not locate libIndexStore: `\(command)` printed no runtime resource path (\(error)); "
                    + "give the library's path")
        }
        // The resource directory is the toolchain's `usr/lib/swift`.
        let lib = resources.deletingLastPathComponent()
        #if os(Windows)
        let library = lib.deletingLastPathComponent().appendingPathComponent("bin")
            .appendingPathComponent("libIndexStore.dll")
        #elseif canImport(Darwin)
        let library = lib.appendingPathComponent("libIndexStore.dylib")
        #else
        let library = lib.appendingPathComponent("libIndexStore.so")
        #endif
        guard FileManager.default.fileExists(atPath: library.fileSystemPath) else {
            throw IndexStoreError(
                "could not locate libIndexStore: no file at \(library.fileSystemPath), where the runtime resource "
                    + "path \(resources.fileSystemPath) from `\(command)` puts it; give the library's path")
        }
        return library.fileSystemPath
    }

    /// Runs `executable` to its exit and returns its status and standard output.
    ///
    /// Its standard error is this process's.
    static func run(
        _ executable: String, _ arguments: [String], in directory: String? = nil
    ) throws -> (status: Int32, output: Data) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let directory {
            process.currentDirectoryURL = URL(fileURLWithPath: directory, isDirectory: true)
        }
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let data = try output.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        return (process.terminationStatus, data)
    }

    private struct TargetInfo: Decodable {
        struct Paths: Decodable {
            let runtimeResourcePath: String
        }

        let paths: Paths
    }
}

extension URL {
    /// The path as the platform's file APIs spell it.
    var fileSystemPath: String {
        withUnsafeFileSystemRepresentation { String(cString: $0!) }
    }
}
