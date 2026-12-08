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
    static func swiftcOnPath() throws(IndexStoreError) -> String {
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

    /// The first `swiftc` on `PATH`, and what it prints with `-print-target-info`: asked once per process.
    static let targetInfo = Result { () throws(IndexStoreError) -> (swiftc: String, output: Data) in
        let swiftc = try swiftcOnPath()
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
        return (swiftc, result.output)
    }

    /// The path of the `libIndexStore` in the toolchain of the first `swiftc` on `PATH`, which its `targetInfo`
    /// implies.
    static func indexStoreLibrary() throws -> String {
        let (swiftc, output) = try targetInfo.get()
        let command = "\(swiftc) -print-target-info"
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

    /// What a process left when it exited.
    struct Run {
        /// Zero if the process exited successfully. Otherwise the nonzero code it ended with: on Windows its whole
        /// 32-bit exit code, an unhandled exception's code included; on macOS and Linux the status it exited with, or
        /// the number of the signal that ended it.
        let status: UInt32
        let output: Data
        let errorOutput: String

        /// The exit status, and the standard error if there was any.
        var failure: String {
            let errors = errorOutput.trimmingCharacters(in: .whitespacesAndNewlines)
            return "exited with status \(status)" + (errors.isEmpty ? "" : ": \(errors)")
        }
    }

    /// Runs `executable` to its exit with the null device as its standard input, collecting its standard output and
    /// standard error.
    ///
    /// A relative `executable` names a file relative to this process's current directory, not `directory`, and no
    /// search path is consulted.
    static func run(_ executable: String, _ arguments: [String], in directory: String? = nil) throws -> Run {
        let executable = URL(fileURLWithPath: executable).fileSystemPath
        let output = try CaptureFile()
        let errors = try CaptureFile()
        let status = try exitStatus(executable, arguments, in: directory, output: output, errors: errors)
        return Run(
            status: status, output: try output.contents(),
            errorOutput: String(decoding: try errors.contents(), as: UTF8.self))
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
