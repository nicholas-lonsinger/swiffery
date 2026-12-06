import Foundation

/// Finds the `libIndexStore` that ships with the default Swift toolchain.
enum LibraryLocator {
  struct NotFound: Error, CustomStringConvertible {
    let description: String
  }

  static func defaultLibrary() throws -> URL {
    let swiftc = try locateSwiftc()
    let binDirectory = swiftc.deletingLastPathComponent()
    #if os(macOS)
    let library = binDirectory.deletingLastPathComponent()
      .appendingPathComponent("lib").appendingPathComponent("libIndexStore.dylib")
    #elseif os(Windows)
    let library = binDirectory.appendingPathComponent("libIndexStore.dll")
    #else
    let library = binDirectory.deletingLastPathComponent()
      .appendingPathComponent("lib").appendingPathComponent("libIndexStore.so")
    #endif
    guard FileManager.default.fileExists(atPath: library.path) else {
      throw NotFound(
        description: "no libIndexStore at \(library.path) (derived from \(swiftc.path)); pass --library"
      )
    }
    return library
  }

  #if os(macOS)
  private static func locateSwiftc() throws -> URL {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
    process.arguments = ["--find", "swiftc"]
    let output = Pipe()
    process.standardOutput = output
    try process.run()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    let path = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    guard process.terminationStatus == 0, !path.isEmpty else {
      throw NotFound(description: "`xcrun --find swiftc` failed; pass --library")
    }
    return URL(fileURLWithPath: path)
  }
  #else
  /// The first `swiftc` on `PATH`, with symlinks resolved so a `/usr/bin/swiftc` link leads into its toolchain.
  private static func locateSwiftc() throws -> URL {
    #if os(Windows)
    let separator: Character = ";"
    let executable = "swiftc.exe"
    #else
    let separator: Character = ":"
    let executable = "swiftc"
    #endif
    let environment = ProcessInfo.processInfo.environment
    let searchPath = environment.first { $0.key.uppercased() == "PATH" }?.value ?? ""
    for directory in searchPath.split(separator: separator) where !directory.isEmpty {
      let candidate = URL(fileURLWithPath: String(directory)).appendingPathComponent(executable)
      if FileManager.default.fileExists(atPath: candidate.path) {
        return candidate.resolvingSymlinksInPath()
      }
    }
    throw NotFound(description: "no \(executable) on PATH; pass --library")
  }
  #endif
}
