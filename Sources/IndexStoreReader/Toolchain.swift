import Foundation
#if os(Windows)
import WinSDK
#endif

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
        let path = searchPath() ?? ""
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

    #if os(Windows)
    /// `PATH`, which Windows looks up ignoring case.
    private static func searchPath() -> String? {
        // The documented limit of an environment variable's value, 32,767 characters, and its terminator.
        let capacity: DWORD = 32_768
        var value = [WCHAR](repeating: 0, count: Int(capacity))
        let length = "PATH".withCString(encodedAs: UTF16.self) { GetEnvironmentVariableW($0, &value, capacity) }
        return length == 0 ? nil : String(decoding: value[..<Int(length)], as: UTF16.self)
    }
    #else
    private static func searchPath() -> String? {
        ProcessInfo.processInfo.environment["PATH"]
    }
    #endif

    /// The path of the `libIndexStore` in `swiftc`'s toolchain, which `swiftc -print-target-info` implies.
    static func indexStoreLibrary(swiftc: String) throws -> String {
        let command = "\(swiftc) -print-target-info"
        let result: Run
        do {
            result = try run(swiftc, ["-print-target-info"])
        } catch {
            throw IndexStoreError(
                "could not locate libIndexStore: could not run \(swiftc) (\(error)); give the library's path")
        }
        guard result.status == 0 else {
            throw IndexStoreError(
                "could not locate libIndexStore: `\(command)` \(result.failure); give the library's path")
        }
        let resources: URL
        do {
            let info = try JSONDecoder().decode(TargetInfo.self, from: result.output)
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

    /// What a process left when it exited.
    struct Run {
        let status: Int32
        let output: Data
        let errorOutput: String

        /// The exit status, and the standard error if there was any.
        var failure: String {
            let errors = errorOutput.trimmingCharacters(in: .whitespacesAndNewlines)
            return "exited with status \(status)" + (errors.isEmpty ? "" : ": \(errors)")
        }
    }

    #if !os(Windows)
    /// Runs `executable` to its exit, collecting its standard output and standard error.
    static func run(_ executable: String, _ arguments: [String], in directory: String? = nil) throws -> Run {
        // Standard error goes to a file, so that the process cannot block on a full pipe that is not being read.
        let errorFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiffery-\(UUID().uuidString).stderr")
        guard FileManager.default.createFile(atPath: errorFile.fileSystemPath, contents: nil) else {
            throw IndexStoreError(
                "could not create \(errorFile.fileSystemPath) to collect the standard error of \(executable)")
        }
        let result = Result { try run(executable, arguments, in: directory, errorFile: errorFile) }
        try FileManager.default.removeItem(at: errorFile)
        return try result.get()
    }

    private static func run(
        _ executable: String, _ arguments: [String], in directory: String?, errorFile: URL
    ) throws -> Run {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let directory {
            process.currentDirectoryURL = URL(fileURLWithPath: directory, isDirectory: true)
        }
        let output = Pipe()
        process.standardOutput = output
        let errors = try FileHandle(forWritingTo: errorFile)
        process.standardError = errors
        let launched = Result { try process.run() }
        try errors.close()
        try launched.get()
        let data = try output.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        let errorOutput = try String(decoding: Data(contentsOf: errorFile), as: UTF8.self)
        return Run(status: process.terminationStatus, output: data, errorOutput: errorOutput)
    }
    #endif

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
