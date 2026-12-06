#if os(Windows)
import Foundation
import WinSDK

extension Toolchain {
    /// Runs `executable` to its exit, collecting its standard output and standard error.
    static func run(_ executable: String, _ arguments: [String], in directory: String? = nil) throws -> Run {
        try ChildProcess(executable, arguments, in: directory).waitForExit()
    }
}

/// A process this one started, with its standard input read from `NUL` and its standard output and error written to
/// files that are deleted once both processes have closed them.
///
/// The process inherits those three handles and no other. `Process` hands a child every inheritable handle open at
/// the time, and a file another thread had open through one, such as the temporary file of an atomic write, could
/// then be neither renamed nor deleted until that child exited.
struct ChildProcess: ~Copyable {
    let process: OwnedHandle
    private let output: OwnedHandle
    private let errors: OwnedHandle
    private let executable: String

    init(_ executable: String, _ arguments: [String], in directory: String?) throws {
        let input = try Self.inheritableHandle(to: "NUL", creating: false, for: executable)
        let output = try Self.standardStream(for: executable)
        let errors = try Self.standardStream(for: executable)
        process = try Self.start(
            executable, arguments, in: directory, standardHandles: [input.raw, output.raw, errors.raw])
        self.output = output
        self.errors = errors
        self.executable = executable
    }

    /// Waits for the process to exit, and returns its exit status and what it wrote.
    consuming func waitForExit() throws -> Toolchain.Run {
        guard WaitForSingleObject(process.raw, WinSDK.INFINITE) == WAIT_OBJECT_0 else {
            throw Self.failure("waiting for", executable)
        }
        var status: DWORD = 0
        guard GetExitCodeProcess(process.raw, &status) else {
            throw Self.failure("reading the exit status of", executable)
        }
        return Toolchain.Run(
            status: Int32(bitPattern: status), output: try Self.contents(of: output.raw, from: executable),
            errorOutput: String(decoding: try Self.contents(of: errors.raw, from: executable), as: UTF8.self))
    }

    /// A file for a standard stream of the process, deleted once both processes have closed it.
    private static func standardStream(for executable: String) throws -> OwnedHandle {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("swiffery-\(UUID().uuidString).out")
        return try inheritableHandle(to: file.fileSystemPath, creating: true, for: executable)
    }

    private static func inheritableHandle(
        to path: String, creating: Bool, for executable: String
    ) throws -> OwnedHandle {
        var attributes = SECURITY_ATTRIBUTES()
        attributes.nLength = DWORD(MemoryLayout<SECURITY_ATTRIBUTES>.size)
        attributes.bInheritHandle = true
        let handle = path.withCString(encodedAs: UTF16.self) { path in
            CreateFileW(
                path, creating ? DWORD(GENERIC_READ) | DWORD(GENERIC_WRITE) : DWORD(GENERIC_READ),
                DWORD(FILE_SHARE_READ) | DWORD(FILE_SHARE_WRITE) | DWORD(FILE_SHARE_DELETE), &attributes,
                creating ? DWORD(CREATE_NEW) : DWORD(OPEN_EXISTING),
                creating ? DWORD(FILE_ATTRIBUTE_TEMPORARY) | DWORD(FILE_FLAG_DELETE_ON_CLOSE) : 0, nil)
        }
        guard let handle, handle != INVALID_HANDLE_VALUE else {
            throw failure("opening \(path) for", executable)
        }
        return OwnedHandle(raw: handle)
    }

    /// Starts `executable` with `standardHandles`, its input, output and error, as the only handles it inherits.
    private static func start(
        _ executable: String, _ arguments: [String], in directory: String?, standardHandles: [HANDLE]
    ) throws -> OwnedHandle {
        var size: SIZE_T = 0
        _ = InitializeProcThreadAttributeList(nil, 1, 0, &size)
        let storage = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: 16)
        defer { storage.deallocate() }
        let attributes = LPPROC_THREAD_ATTRIBUTE_LIST(storage)
        guard InitializeProcThreadAttributeList(attributes, 1, 0, &size) else {
            throw failure("preparing to start", executable)
        }
        defer { DeleteProcThreadAttributeList(attributes) }
        // The attribute list keeps a pointer to the handles until it is deleted.
        let inherited = UnsafeMutablePointer<HANDLE>.allocate(capacity: standardHandles.count)
        defer { inherited.deallocate() }
        inherited.initialize(from: standardHandles, count: standardHandles.count)
        // PROC_THREAD_ATTRIBUTE_HANDLE_LIST, which winbase.h computes with a macro Swift does not import.
        let handleList: DWORD_PTR = 0x0002_0002
        guard
            UpdateProcThreadAttribute(
                attributes, 0, handleList, inherited, SIZE_T(MemoryLayout<HANDLE>.stride * standardHandles.count), nil,
                nil)
        else {
            throw failure("listing the handles of", executable)
        }
        var startup = STARTUPINFOEXW()
        startup.StartupInfo.cb = DWORD(MemoryLayout<STARTUPINFOEXW>.size)
        startup.StartupInfo.dwFlags = DWORD(STARTF_USESTDHANDLES)
        startup.StartupInfo.hStdInput = standardHandles[0]
        startup.StartupInfo.hStdOutput = standardHandles[1]
        startup.StartupInfo.hStdError = standardHandles[2]
        startup.lpAttributeList = attributes
        var information = PROCESS_INFORMATION()
        let commandLine = ([executable] + arguments).map(quoted).joined(separator: " ")
        let started = commandLine.withCString(encodedAs: UTF16.self) { command in
            withWideString(directory) { currentDirectory in
                withUnsafeMutablePointer(to: &startup) { startup in
                    CreateProcessW(
                        nil, UnsafeMutablePointer(mutating: command), nil, nil, true,
                        DWORD(EXTENDED_STARTUPINFO_PRESENT), nil, currentDirectory, startup.pointer(to: \.StartupInfo),
                        &information)
                }
            }
        }
        guard started else {
            throw failure("starting", executable)
        }
        CloseHandle(information.hThread)
        return OwnedHandle(raw: information.hProcess)
    }

    private static func withWideString<Result>(
        _ string: String?, _ body: (UnsafePointer<WCHAR>?) -> Result
    ) -> Result {
        guard let string else {
            return body(nil)
        }
        return string.withCString(encodedAs: UTF16.self) { body($0) }
    }

    /// `argument` written so that the C runtime reads it back from a command line as one argument.
    private static func quoted(_ argument: String) -> String {
        guard argument.isEmpty || argument.contains(where: { " \t\n\u{0B}\"".contains($0) }) else {
            return argument
        }
        var quoted = "\""
        var backslashes = 0
        for character in argument {
            switch character {
            case "\\":
                backslashes += 1
                continue
            case "\"":
                quoted += String(repeating: "\\", count: 2 * backslashes + 1) + "\""
            default:
                quoted += String(repeating: "\\", count: backslashes) + String(character)
            }
            backslashes = 0
        }
        return quoted + String(repeating: "\\", count: 2 * backslashes) + "\""
    }

    /// What the process wrote to `file`, whose position it shares.
    private static func contents(of file: HANDLE, from executable: String) throws -> Data {
        guard SetFilePointerEx(file, LARGE_INTEGER(QuadPart: 0), nil, DWORD(FILE_BEGIN)) else {
            throw failure("reading the output of", executable)
        }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while true {
            var count: DWORD = 0
            let read = buffer.withUnsafeMutableBytes { ReadFile(file, $0.baseAddress, DWORD($0.count), &count, nil) }
            guard read else {
                throw failure("reading the output of", executable)
            }
            if count == 0 {
                return data
            }
            data.append(contentsOf: buffer[..<Int(count)])
        }
    }

    private static func failure(_ step: String, _ executable: String) -> IndexStoreError {
        IndexStoreError("\(step) \(executable) failed with Windows error \(GetLastError())")
    }
}

/// A handle, closed when its owner is destroyed.
struct OwnedHandle: ~Copyable {
    let raw: HANDLE

    deinit {
        CloseHandle(raw)
    }
}
#endif
