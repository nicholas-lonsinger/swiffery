import Foundation
import Testing

@testable import IndexStoreReader

#if os(Windows)
import WinSDK
#endif

struct ToolchainTests {
    @Test func aFailedRunCarriesItsStandardError() throws {
        let result = try Toolchain.run(Toolchain.swiftcOnPath(), ["-no-such-option"])
        #expect(result.status != 0)
        #expect(result.failure.contains("-no-such-option"))
    }

    /// An argument with spaces, quotes and a trailing backslash reaches the program as written, which `swiftc` shows by
    /// naming it in its error.
    @Test func anArgumentReachesTheProgramAsWritten() throws {
        let name = #"a "b" \"#
        let result = try Toolchain.run(Toolchain.swiftcOnPath(), ["-module-name", name])
        #expect(result.failure.contains("module name \"\(name)\" is not a valid identifier"))
    }

    #if os(Windows)
    /// A file another thread opened through an inheritable handle, as the C runtime opens the temporary file of an
    /// atomic write, can be deleted once that thread closes it, while a process started meanwhile still runs.
    @Test func aStartedProcessKeepsNoFileItWasNotGivenOpen() throws {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiffery-\(UUID().uuidString).held").fileSystemPath
        var attributes = SECURITY_ATTRIBUTES()
        attributes.nLength = DWORD(MemoryLayout<SECURITY_ATTRIBUTES>.size)
        attributes.bInheritHandle = true
        let opened = file.withCString(encodedAs: UTF16.self) {
            CreateFileW(
                $0, DWORD(GENERIC_WRITE), DWORD(FILE_SHARE_READ) | DWORD(FILE_SHARE_WRITE), &attributes,
                DWORD(CREATE_NEW), 0, nil)
        }
        let handle = try #require(opened.flatMap { $0 == INVALID_HANDLE_VALUE ? nil : $0 }, "\(GetLastError())")
        let systemRoot = try #require(ProcessInfo.processInfo.environment["SystemRoot"])
        let ping = URL(fileURLWithPath: systemRoot, isDirectory: true).appendingPathComponent("System32")
            .appendingPathComponent("PING.EXE").fileSystemPath
        let child = try ChildProcess(ping, ["-n", "3", "127.0.0.1"], in: nil)
        CloseHandle(handle)
        let deleted = file.withCString(encodedAs: UTF16.self) { DeleteFileW($0) }
        let error = deleted ? 0 : GetLastError()
        let running = WaitForSingleObject(child.process.raw, 0) == DWORD(WAIT_TIMEOUT)
        _ = try child.waitForExit()
        if !deleted {
            try? FileManager.default.removeItem(atPath: file)
        }
        try #require(running, "the process exited before the file was deleted")
        #expect(deleted, "deleting the file failed with Windows error \(error) while the process ran")
    }
    #endif
}
