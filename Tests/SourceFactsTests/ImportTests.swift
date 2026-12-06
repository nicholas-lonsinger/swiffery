import Testing

@testable import SourceFacts

struct ImportTests {
    @Test func anImportKeepsItsPathKindAttributesAndModifiers() {
        let facts = FileFacts(
            parsing: """
                import Foundation
                @testable import App
                @_exported public import Shared
                import struct Foundation.Date
                @preconcurrency internal import class Dispatch.DispatchQueue
                @_spi(Private) import Kit
                """)
        #expect(
            facts.imports.map { "\($0.path) \($0.kind ?? "-") \($0.position.line):\($0.position.column)" } == [
                #"["Foundation"] - 1:8"#,
                #"["App"] - 2:18"#,
                #"["Shared"] - 3:26"#,
                #"["Foundation", "Date"] struct 4:15"#,
                #"["Dispatch", "DispatchQueue"] class 5:39"#,
                #"["Kit"] - 6:23"#,
            ])
        #expect(
            facts.imports.map { $0.attributes.map { "\($0.name)(\($0.arguments ?? "-"))" } } == [
                [], ["testable(-)"], ["_exported(-)"], [], ["preconcurrency(-)"], ["_spi(Private)"],
            ])
        #expect(facts.imports.map { $0.modifiers.map(\.name) } == [[], [], ["public"], [], ["internal"], []])
        #expect(facts.declarations.isEmpty)
    }
}
