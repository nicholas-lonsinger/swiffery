import Foundation
import ResourceReferences
import Testing

/// Each fixture nests `depth` levels deep beside a reference to the class `Deep`, and is read on a thread with a
/// 512 KB stack, the size of a secondary thread's on Apple platforms.
struct DeepNestingTests {
    static let depth = 10_000

    @Test func aDeepScriptingDefinitionIsReadOrRejected() async {
        let sdef =
            "<dictionary><suite name=\"s\" code=\"ssss\">"
            + String(repeating: "<class name=\"c\" code=\"cccc\">", count: Self.depth) + "<cocoa class=\"Deep\"/>"
            + String(repeating: "</class>", count: Self.depth) + "</suite></dictionary>"
        // libxml2 may refuse the depth; either outcome is a return, not a crash.
        expectDeepOrRejected(await Self.namesOnSmallStack(.scriptingDefinition, Data(sdef.utf8)))
    }

    @Test func aDeepXMLPropertyListIsReadOrRejected() async {
        let plist =
            "<plist><dict><key>NSPrincipalClass</key><string>Deep</string><key>Nested</key>"
            + String(repeating: "<array>", count: Self.depth) + String(repeating: "</array>", count: Self.depth)
            + "</dict></plist>"
        expectDeepOrRejected(await Self.namesOnSmallStack(.propertyList, Data(plist.utf8)))
    }

    /// CoreFoundation on Apple platforms reads this fixture 511 levels deep and rejects it 512 deep.
    @Test(arguments: [511, depth])
    func aDeepBinaryPropertyListIsReadOrRejected(depth: Int) async {
        expectDeepOrRejected(await Self.namesOnSmallStack(.propertyList, Self.binaryPropertyList(depth: depth)))
    }

    @Test func aDeepOldStylePropertyListIsRead() async throws {
        let plist =
            "{ NSPrincipalClass = Deep; Nested = " + String(repeating: "(", count: Self.depth)
            + String(repeating: ")", count: Self.depth) + "; }"
        #expect(try await Self.namesOnSmallStack(.propertyList, Data(plist.utf8)).get() == [.runtime("Deep")])
    }

    @Test func aDeepXcodeProjectIsRead() async throws {
        let project =
            "{ objects = " + String(repeating: "{ a = ", count: Self.depth) + "{}"
            + String(repeating: "; }", count: Self.depth) + "; INFOPLIST_KEY_NSPrincipalClass = Deep; }"
        #expect(try await Self.namesOnSmallStack(.xcodeProject, Data(project.utf8)).get() == [.runtime("Deep")])
    }

    private func expectDeepOrRejected(_ result: Result<[ClassName], ResourceError>) {
        if case .success(let names) = result { #expect(names == [.runtime("Deep")]) }
    }

    private static func namesOnSmallStack(
        _ format: ResourceFormat, _ contents: Data
    ) async -> Result<[ClassName], ResourceError> {
        await withCheckedContinuation { continuation in
            let thread = Thread {
                continuation.resume(
                    returning: Result { () throws(ResourceError) in
                        try format.classReferences(in: contents).map(\.name)
                    })
            }
            thread.stackSize = 512 * 1024
            thread.start()
        }
    }

    /// `{NSPrincipalClass = Deep; Nested = [[[…]]]}` in the binary format, written byte by byte from the layout in
    /// CoreFoundation's `CFBinaryPList.c`: a header, the objects, a table of their offsets, and a trailer.
    private static func binaryPropertyList(depth: Int) -> Data {
        func reference(_ index: Int) -> [UInt8] { withUnsafeBytes(of: UInt32(index).bigEndian, Array.init) }
        func ascii(_ string: String) -> [UInt8] {
            let count = UInt8(string.utf8.count)
            return (count < 15 ? [0x50 | count] : [0x5F, 0x10, count]) + Array(string.utf8)
        }
        // Object 0 is the root dictionary: two key references, then two value references.
        var objects: [[UInt8]] = [
            [0xD2] + reference(1) + reference(2) + reference(3) + reference(4),
            ascii("NSPrincipalClass"), ascii("Nested"), ascii("Deep"),
        ]
        // Objects 4 through 4 + depth - 1 are arrays of one element, the next object.
        for level in 0..<depth { objects.append([0xA1] + reference(5 + level)) }
        objects.append([0xA0])
        var bytes = Array("bplist00".utf8)
        var offsets: [Int] = []
        for object in objects {
            offsets.append(bytes.count)
            bytes += object
        }
        let tableOffset = bytes.count
        for offset in offsets { bytes += reference(offset) }
        func big64(_ value: Int) -> [UInt8] { withUnsafeBytes(of: UInt64(value).bigEndian, Array.init) }
        bytes += [0, 0, 0, 0, 0, 0, 4, 4] + big64(objects.count) + big64(0) + big64(tableOffset)
        return Data(bytes)
    }
}
