internal import SwiftSyntax

/// Converts a tree's absolute positions to lines and UTF-8 columns.
struct Locations {
    private let converter: SourceLocationConverter

    init(_ tree: SourceFileSyntax) {
        converter = SourceLocationConverter(fileName: "", tree: tree)
    }

    func position(_ absolute: AbsolutePosition) -> Position {
        let location = converter.location(for: absolute)
        return Position(line: location.line, column: location.column)
    }

    /// Where the token's text starts.
    func position(of token: TokenSyntax) -> Position {
        position(token.positionAfterSkippingLeadingTrivia)
    }

    func range(from start: some SyntaxProtocol, through end: some SyntaxProtocol) -> Range<Position> {
        position(start.positionAfterSkippingLeadingTrivia)..<position(end.endPositionBeforeTrailingTrivia)
    }

    func range(of node: some SyntaxProtocol) -> Range<Position> {
        range(from: node, through: node)
    }
}
