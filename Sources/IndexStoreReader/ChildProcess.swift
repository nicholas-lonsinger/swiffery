import Foundation

#if os(Windows)
import WinSDK

/// A file a process writes one of its standard streams to, deleted once every handle to it is closed.
struct CaptureFile: ~Copyable {
    fileprivate let handle: OwnedHandle

    init() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("swiffery-\(UUID().uuidString).out")
        handle = try OwnedHandle.temporaryFile(at: file.fileSystemPath)
    }

    /// What the process wrote, read from the start through the file position it shared.
    func contents() throws -> Data {
        let file = handle.raw
        try WindowsError.check(
            SetFilePointerEx(file, LARGE_INTEGER(QuadPart: 0), nil, DWORD(FILE_BEGIN)), "rewinding a capture file")
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while true {
            var count: DWORD = 0
            try buffer.withUnsafeMutableBytes { bytes in
                try WindowsError.check(
                    ReadFile(file, bytes.baseAddress, DWORD(bytes.count), &count, nil), "reading a capture file")
            }
            if count == 0 {
                return data
            }
            data.append(contentsOf: buffer[..<Int(count)])
        }
    }
}

extension Toolchain {
    /// Runs `executable`, a full path, with `output` and `errors` as its standard output and error, and returns its
    /// exit status.
    static func exitStatus(
        _ executable: String, _ arguments: [String], in directory: String?, output: borrowing CaptureFile,
        errors: borrowing CaptureFile
    ) throws -> UInt32 {
        try ChildProcess(executable, arguments, in: directory, output: output, errors: errors).waitForExit()
    }
}

/// A process started with the null device as its standard input and two capture files as its standard output and
/// error, which are the only handles it inherits.
///
/// `Process` hands a child every inheritable handle open at the time, and a file another thread had open through one,
/// such as the temporary file of an atomic write, could then be neither renamed nor deleted until that child exited.
struct ChildProcess: ~Copyable {
    let process: OwnedHandle
    private let executable: String

    /// Starts `executable`, a full path, in `directory`, or in this process's current directory if it is `nil`.
    init(
        _ executable: String, _ arguments: [String], in directory: String?, output: borrowing CaptureFile,
        errors: borrowing CaptureFile
    ) throws {
        // A handle list admits only inheritable handles. These three are, and close when this initializer returns.
        let input = try OwnedHandle.inheritableNullDevice()
        let inheritedOutput = try output.handle.inheritableCopy()
        let inheritedErrors = try errors.handle.inheritableCopy()
        let standardHandles = [input.raw, inheritedOutput.raw, inheritedErrors.raw]
        let handleList = try HandleList.naming(standardHandles)
        var startup = STARTUPINFOEXW()
        startup.StartupInfo.cb = DWORD(MemoryLayout<STARTUPINFOEXW>.size)
        startup.StartupInfo.dwFlags = DWORD(STARTF_USESTDHANDLES)
        startup.StartupInfo.hStdInput = standardHandles[0]
        startup.StartupInfo.hStdOutput = standardHandles[1]
        startup.StartupInfo.hStdError = standardHandles[2]
        startup.lpAttributeList = handleList.attributes
        let applicationName = Array(executable.utf16) + [0]
        // CreateProcessW may write to the command line it is given.
        var commandLine = Array(WindowsCommandLine.make(executable, arguments).utf16) + [0]
        var information = PROCESS_INFORMATION()
        try Self.withWideString(directory) { currentDirectory in
            try withUnsafeMutablePointer(to: &startup) { startup in
                try WindowsError.check(
                    CreateProcessW(
                        applicationName, &commandLine, nil, nil, true, DWORD(EXTENDED_STARTUPINFO_PRESENT), nil,
                        currentDirectory, startup.pointer(to: \.StartupInfo), &information),
                    "starting \(executable)")
            }
        }
        CloseHandle(information.hThread)
        process = OwnedHandle(raw: information.hProcess)
        self.executable = executable
    }

    /// Waits for the process to exit, and returns its exit code.
    consuming func waitForExit() throws -> UInt32 {
        let process = self.process.raw
        let executable = self.executable
        try WindowsError.check(
            WaitForSingleObject(process, WinSDK.INFINITE) == WAIT_OBJECT_0, "waiting for \(executable)")
        var status: DWORD = 0
        try WindowsError.check(GetExitCodeProcess(process, &status), "reading the exit code of \(executable)")
        return status
    }

    private static func withWideString<Result>(
        _ string: String?, _ body: (UnsafePointer<WCHAR>?) throws -> Result
    ) rethrows -> Result {
        guard let string else {
            return try body(nil)
        }
        return try string.withCString(encodedAs: UTF16.self) { try body($0) }
    }
}

/// An attribute list naming the only handles a process inherits, with the buffers it points into.
private struct HandleList: ~Copyable {
    let attributes: LPPROC_THREAD_ATTRIBUTE_LIST
    private let storage: UnsafeMutableRawPointer
    private let handles: UnsafeMutableBufferPointer<HANDLE>

    static func naming(_ handles: [HANDLE]) throws -> HandleList {
        let list = try HandleList(handles)
        try list.listHandles()
        return list
    }

    private init(_ handles: [HANDLE]) throws {
        var size: SIZE_T = 0
        _ = InitializeProcThreadAttributeList(nil, 1, 0, &size)
        let storage = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: 16)
        guard InitializeProcThreadAttributeList(LPPROC_THREAD_ATTRIBUTE_LIST(storage), 1, 0, &size) else {
            let code = GetLastError()
            storage.deallocate()
            throw WindowsError(code: code, step: "preparing the handles a process inherits")
        }
        self.storage = storage
        attributes = LPPROC_THREAD_ATTRIBUTE_LIST(storage)
        self.handles = .allocate(capacity: handles.count)
        _ = self.handles.initialize(from: handles)
    }

    private func listHandles() throws {
        // PROC_THREAD_ATTRIBUTE_HANDLE_LIST, which winbase.h computes with a macro Swift does not import.
        let handleList: DWORD_PTR = 0x0002_0002
        try WindowsError.check(
            UpdateProcThreadAttribute(
                attributes, 0, handleList, handles.baseAddress, SIZE_T(MemoryLayout<HANDLE>.stride * handles.count),
                nil, nil),
            "listing the handles a process inherits")
    }

    // UpdateProcThreadAttribute: the value "must persist until the attribute list is destroyed".
    deinit {
        DeleteProcThreadAttributeList(attributes)
        storage.deallocate()
        handles.deallocate()
    }
}

/// A handle, closed when its owner is destroyed.
struct OwnedHandle: ~Copyable {
    let raw: HANDLE

    init(raw: HANDLE) {
        self.raw = raw
    }

    /// Creates a file that is deleted once every handle to it is closed, open for reading and writing through a handle
    /// no process inherits.
    static func temporaryFile(at path: String) throws -> OwnedHandle {
        let handle = try path.withCString(encodedAs: UTF16.self) { path in
            try opened(
                CreateFileW(
                    path, DWORD(GENERIC_READ) | DWORD(GENERIC_WRITE),
                    DWORD(FILE_SHARE_READ) | DWORD(FILE_SHARE_WRITE) | DWORD(FILE_SHARE_DELETE), nil, DWORD(CREATE_NEW),
                    DWORD(FILE_ATTRIBUTE_TEMPORARY) | DWORD(FILE_FLAG_DELETE_ON_CLOSE), nil),
                "creating a capture file")
        }
        return OwnedHandle(raw: handle)
    }

    /// Opens the null device for reading through a handle that a process started meanwhile can inherit.
    static func inheritableNullDevice() throws -> OwnedHandle {
        var attributes = SECURITY_ATTRIBUTES()
        attributes.nLength = DWORD(MemoryLayout<SECURITY_ATTRIBUTES>.size)
        attributes.bInheritHandle = true
        let handle = try "NUL".withCString(encodedAs: UTF16.self) { path in
            try opened(
                CreateFileW(
                    path, DWORD(GENERIC_READ), DWORD(FILE_SHARE_READ) | DWORD(FILE_SHARE_WRITE), &attributes,
                    DWORD(OPEN_EXISTING), 0, nil),
                "opening the null device")
        }
        return OwnedHandle(raw: handle)
    }

    /// A second handle to the same object, which a process started meanwhile can inherit.
    borrowing func inheritableCopy() throws -> OwnedHandle {
        var copy: HANDLE?
        try WindowsError.check(
            DuplicateHandle(
                GetCurrentProcess(), raw, GetCurrentProcess(), &copy, 0, true, DWORD(DUPLICATE_SAME_ACCESS)),
            "copying a handle")
        return OwnedHandle(raw: copy!)
    }

    /// The handle `CreateFileW` returned, or the error it left if it returned none.
    private static func opened(_ handle: HANDLE?, _ step: @autoclosure () -> String) throws -> HANDLE {
        guard let handle, handle != INVALID_HANDLE_VALUE else {
            throw WindowsError(code: GetLastError(), step: step())
        }
        return handle
    }

    deinit {
        CloseHandle(raw)
    }
}

/// A Windows call that failed, and the error code it left.
struct WindowsError: Error, CustomStringConvertible {
    let code: DWORD
    let step: String

    var description: String {
        "\(step) failed with Windows error \(code)"
    }

    /// Throws the calling thread's last-error code if `succeeded` is false.
    static func check(_ succeeded: Bool, _ step: @autoclosure () -> String) throws {
        guard succeeded else {
            throw WindowsError(code: GetLastError(), step: step())
        }
    }
}
#else
/// A file a process writes one of its standard streams to, removed by name as soon as it is open, through a descriptor
/// no process inherits unless it is given it as a standard stream.
struct CaptureFile: ~Copyable {
    fileprivate let handle: FileHandle

    init() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("swiffery-\(UUID().uuidString).out")
            .fileSystemPath
        let descriptor = open(path, O_RDWR | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else {
            throw IndexStoreError("could not create a capture file: \(String(cString: strerror(errno)))")
        }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        guard unlink(path) == 0 else {
            throw IndexStoreError("could not remove a capture file: \(String(cString: strerror(errno)))")
        }
        self.handle = handle
    }

    /// What the process wrote, read from the start through the file position it shared.
    func contents() throws -> Data {
        try handle.seek(toOffset: 0)
        return try handle.readToEnd() ?? Data()
    }
}

extension Toolchain {
    /// Runs `executable`, a full path, with `output` and `errors` as its standard output and error, and returns its
    /// exit status, or the number of the signal that ended it.
    static func exitStatus(
        _ executable: String, _ arguments: [String], in directory: String?, output: borrowing CaptureFile,
        errors: borrowing CaptureFile
    ) throws -> UInt32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let directory {
            process.currentDirectoryURL = URL(fileURLWithPath: directory, isDirectory: true)
        }
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output.handle
        process.standardError = errors.handle
        try process.run()
        process.waitUntilExit()
        return UInt32(bitPattern: process.terminationStatus)
    }
}
#endif
