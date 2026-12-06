import SourceFacts

/// An `ignore` or `ignore:all` directive, and what it covers in its file.
struct Ignore {
    let file: FileID
    let directive: Directive
    let extent: Extent
    /// Whether this store compiled any of what it covers: `false` for one whose declarations are all in clauses this
    /// store did not compile.
    let coversCompiledCode: Bool

    enum Extent {
        case file
        /// The ranges of the declarations it is on.
        case declarations([Range<Position>])
    }

    /// Whether code written at `position` in the file is covered.
    func covers(_ position: Position) -> Bool {
        switch extent {
        case .file: true
        case .declarations(let ranges): ranges.contains { $0.contains(position) }
        }
    }
}

extension Codebase {
    /// Every `ignore` and `ignore:all` directive in the first-party files.
    var ignores: [Ignore] {
        files.enumerated().flatMap { file, facts in
            facts.directives.compactMap { directive -> Ignore? in
                switch directive.effect {
                case .file:
                    Ignore(file: file, directive: directive, extent: .file, coversCompiledCode: true)
                case .declarations(let indices):
                    Ignore(
                        file: file, directive: directive,
                        extent: .declarations(indices.map { facts.declarations[$0].range }),
                        coversCompiledCode: indices.contains { isCompiled(facts.declarations[$0].clause, in: file) })
                case .import, .parameters, .unattached, .malformed, .missingParameters:
                    nil
                }
            }
        }
    }
}
