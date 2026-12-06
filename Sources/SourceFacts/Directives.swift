internal import SwiftSyntax

extension Directive {
    private static let prefix = "// swiffery:"

    /// Every directive in the tree's comments.
    ///
    /// Only a line comment starting with `prefix` is one; doc comments and block comments never are, though they
    /// count toward which comment is the file's first.
    static func all(
        in tree: SourceFileSyntax, _ locations: Locations, written: [SyntaxIdentifier: Written],
        declarations: [Declaration]
    ) -> [Directive] {
        var directives: [Directive] = []
        var isFirstComment = true
        for token in tree.tokens(viewMode: .sourceAccurate) {
            for (trivia, start, isLeading) in [
                (token.leadingTrivia, token.position, true),
                (token.trailingTrivia, token.endPositionBeforeTrailingTrivia, false),
            ] {
                var position = start
                for piece in trivia {
                    defer { position = position.advanced(by: piece.sourceLength.utf8Length) }
                    guard piece.isComment else {
                        continue
                    }
                    defer { isFirstComment = false }
                    guard case .lineComment(let text) = piece, text.hasPrefix(prefix) else {
                        continue
                    }
                    let (command, reason) = parse(text)
                    let target = target(of: token, leading: isLeading, locations, written: written)
                    directives.append(
                        Directive(
                            position: locations.position(position),
                            text: text,
                            reason: reason,
                            effect: Effect(
                                command, on: target, isFirstComment: isFirstComment, declarations: declarations)))
                }
            }
        }
        return directives
    }

    fileprivate enum Command {
        case ignore
        case ignoreAll
        case ignoreParameters([String])
    }

    /// The command and reason a directive's text spells; a `nil` command for text that spells none.
    private static func parse(_ text: String) -> (Command?, reason: String?) {
        let body = text.dropFirst(prefix.count)
        let separator = body.indices.first { body[$0...].hasPrefix(" - ") }
        let words = (separator.map { body[..<$0] } ?? body).droppingTrailingWhitespace
        let reason = separator.map { body[body.index($0, offsetBy: 3)...].trimmed }
            .flatMap { $0.isEmpty ? nil : String($0) }
        let parameters = "ignore:parameters "
        if words == "ignore" {
            return (.ignore, reason)
        } else if words == "ignore:all" {
            return (.ignoreAll, reason)
        } else if words.hasPrefix(parameters) {
            let names = words.dropFirst(parameters.count).split(separator: ",", omittingEmptySubsequences: false)
                .map(\.trimmed)
            let valid = names.allSatisfy { !$0.isEmpty && !$0.contains(where: \.isWhitespace) }
            return (valid ? .ignoreParameters(names.map(String.init)) : nil, reason)
        }
        return (nil, reason)
    }

    /// What a comment on `token` is written on: the outermost declaration or import whose stretch from first token
    /// to name holds `token`, for a comment before it, or holds `token`'s line, for a comment after it.
    private static func target(
        of token: TokenSyntax, leading: Bool, _ locations: Locations, written: [SyntaxIdentifier: Written]
    ) -> Written.Target? {
        let start = token.positionAfterSkippingLeadingTrivia
        let line = locations.position(start).line
        var target: Written.Target?
        var ancestor = token.parent
        while let node = ancestor {
            if let syntax = written[node.id] {
                let first = locations.position(syntax.header.lowerBound).line
                let last = locations.position(syntax.header.upperBound).line
                if leading ? syntax.header.contains(start) : (first...last).contains(line) {
                    target = syntax.target
                }
            }
            ancestor = node.parent
        }
        return target
    }
}

extension Directive.Effect {
    fileprivate init(
        _ command: Directive.Command?, on target: Written.Target?, isFirstComment: Bool, declarations: [Declaration]
    ) {
        switch (command, target) {
        case (nil, _):
            self = .malformed
        case (.ignoreAll?, _):
            self = isFirstComment ? .file : .unattached
        case (_?, nil):
            self = .unattached
        case (.ignore?, .declarations(let indices)?):
            self = .declarations(indices)
        case (.ignore?, .import(let index)?):
            self = .import(index)
        case (.ignoreParameters(let names)?, .import?):
            self = .missingParameters(names)
        case (.ignoreParameters(let names)?, .declarations(let indices)?):
            let missing = names.filter { name in
                indices.contains { index in !declarations[index].parameters.contains { $0.name == name } }
            }
            self = missing.isEmpty ? .parameters(names, of: indices) : .missingParameters(missing)
        }
    }
}

extension Substring {
    fileprivate var trimmed: Substring {
        droppingTrailingWhitespace.drop(while: \.isWhitespace)
    }

    fileprivate var droppingTrailingWhitespace: Substring {
        self[..<(lastIndex { !$0.isWhitespace }.map(index(after:)) ?? startIndex)]
    }
}
