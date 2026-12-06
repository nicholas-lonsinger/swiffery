import Foundation

#if canImport(FoundationXML)
    import FoundationXML
#endif

/// Receives an XML document's elements in document order. A handler that throws stops the parse.
protocol MarkupHandler: AnyObject {
    /// An element starts; `line` is the line its start tag ends on.
    func start(_ name: String, attributes: [String: String], line: Int) throws(ResourceError)
    func end(line: Int) throws(ResourceError)
    /// Text or CDATA written directly in the innermost open element.
    func text(_ text: String)
}

/// Streams the XML document `contents` into `handler`. External entities are not loaded.
func parseMarkup(_ contents: Data, into handler: any MarkupHandler) throws(ResourceError) {
    let delegate = MarkupDelegate(handler)
    let parser = XMLParser(data: contents)
    parser.delegate = delegate
    let parsed = parser.parse()
    if let error = delegate.error { throw error }
    guard parsed else { throw ResourceError(line: nil, message: "the file is not well-formed XML") }
}

private final class MarkupDelegate: NSObject, XMLParserDelegate {
    private let handler: any MarkupHandler
    /// The first problem the parser or the handler found, with the line it was found on.
    private(set) var error: ResourceError?

    init(_ handler: any MarkupHandler) {
        self.handler = handler
    }

    func parser(
        _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName: String?,
        attributes: [String: String]
    ) {
        call(parser) { () throws(ResourceError) in
            try handler.start(elementName, attributes: attributes, line: parser.lineNumber)
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        call(parser) { () throws(ResourceError) in try handler.end(line: parser.lineNumber) }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if error == nil { handler.text(string) }
    }

    func parser(_ parser: XMLParser, foundCDATA block: Data) {
        if error == nil { handler.text(String(decoding: block, as: UTF8.self)) }
    }

    // Outside Apple platforms `lineNumber` has moved to the end of the input once `parse()` returns.
    func parser(_ parser: XMLParser, parseErrorOccurred parseError: any Error) {
        if error == nil { error = ResourceError(line: parser.lineNumber, message: "the file is not well-formed XML") }
    }

    private func call(_ parser: XMLParser, _ body: () throws(ResourceError) -> Void) {
        guard error == nil else { return }
        do {
            try body()
        } catch {
            self.error = error
            parser.abortParsing()
        }
    }
}

extension ClassReference {
    /// The `class` attribute of every `cocoa` element in a scripting definition. An `xi:include` is not followed.
    static func inScriptingDefinition(_ contents: Data) throws(ResourceError) -> [ClassReference] {
        let classes = CocoaClasses()
        try parseMarkup(contents, into: classes)
        return classes.references
    }
}

private final class CocoaClasses: MarkupHandler {
    private(set) var references: [ClassReference] = []
    private var open: [String] = []

    func start(_ name: String, attributes: [String: String], line: Int) {
        if name == "cocoa", let parent = open.last, let written = attributes["class"],
            let className = ClassName(written: written)
        {
            references.append(ClassReference(name: className, line: line, origin: .scriptingDefinition(element: parent)))
        }
        open.append(name)
    }

    func end(line: Int) {
        open.removeLast()
    }

    func text(_ text: String) {}
}
