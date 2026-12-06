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

    /// Each argument is written as Microsoft's "Parsing C command-line arguments" reads it back.
    @Test(arguments: [
        // Whitespace delimits arguments; a quoted string is one argument.
        ("a b c", #""a b c""#),
        // A backslash followed by a quote yields a literal quote.
        (#"ab"c"#, #""ab\"c""#),
        // Backslashes not followed by a quote are literal.
        (#"\"#, #"\"#),
        (#"a\\b c"#, #""a\\b c""#),
        // 2n + 1 backslashes followed by a quote yield n backslashes and a literal quote.
        (#"a\"b"#, #""a\\\"b""#),
        // 2n backslashes followed by a quote yield n backslashes, and the quote ends the quoted string.
        (#"a b\"#, #""a b\\""#),
        (#"a b\\"#, #""a b\\\\""#),
        ("", #""""#),
        // A quote or a space followed by a combining mark still delimits.
        ("\"\u{301}", "\"\\\"\u{301}\""),
        ("a \u{301}", "\"a \u{301}\""),
    ])
    func anArgumentIsQuotedForTheCRuntime(argument: String, expected: String) {
        #expect(Array(WindowsCommandLine.quoted(argument).unicodeScalars) == Array(expected.unicodeScalars))
    }

    #if os(Windows)
    /// Every argument over an alphabet of the characters the C runtime's rules name, and a combining mark, comes back
    /// from the system's own parser as written, behind a program path with a space in it.
    @Test func everyArgumentComesBackFromTheSystemsParser() throws {
        let executable = #"C:\Program Files\x.exe"#
        let alphabet = [" ", "\t", "\"", #"\"#, "\u{301}", "a"]
        var arguments = [""]
        var longest = [""]
        for _ in 1...4 {
            longest = longest.flatMap { prefix in alphabet.map { prefix + $0 } }
            arguments += longest
        }
        for argument in arguments {
            let commandLine = WindowsCommandLine.make(executable, [argument, argument])
            var count: Int32 = 0
            let parsed = try #require(
                commandLine.withCString(encodedAs: UTF16.self) { CommandLineToArgvW($0, &count) }, "\(GetLastError())")
            let words = (0..<Int(count)).map { String(decodingCString: parsed[$0]!, as: UTF16.self) }
            LocalFree(parsed)
            #expect(
                words.map { Array($0.unicodeScalars) } == [executable, argument, argument].map { Array($0.unicodeScalars) },
                "\(commandLine)")
        }
    }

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
        let output = try CaptureFile()
        let errors = try CaptureFile()
        let child = try ChildProcess(ping, ["-n", "3", "127.0.0.1"], in: nil, output: output, errors: errors)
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
