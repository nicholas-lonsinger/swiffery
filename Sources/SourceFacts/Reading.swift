internal import SwiftParser
internal import SwiftSyntax

extension FileFacts {
    /// Reads the facts of one file's Swift source.
    public init(parsing source: String) {
        let tree = Parser.parse(source: source)
        let locations = Locations(tree)
        let clauses = ClauseTable(tree, locations)
        let collector = Collector(tree, locations, clauses, usage: NameUsage(tree, locations))
        let (declarations, written) = collector.finished()
        self.init(
            declarations: declarations,
            imports: collector.imports,
            clauses: clauses.clauses,
            directives: Directive.all(in: tree, locations, written: written, declarations: declarations),
            hasTopLevelCode: collector.hasTopLevelCode,
            sugaredTypeCalls: collector.sugaredTypeCalls,
            memberNames: collector.memberNames,
            closures: collector.closures,
            literals: collector.literals,
            impliedTypes: collector.impliedTypes)
    }
}
