import Foundation

#if canImport(FoundationXML)
    import FoundationXML
#endif

/// An XML element, with the elements written in it and the text written directly in it.
struct MarkupElement {
    /// The qualified name, prefix included.
    let name: String
    let attributes: [String: String]
    /// The line the start tag ends on.
    let line: Int
    var children: [MarkupElement] = []
    var text = ""

    /// The root element of an XML document. External entities are not loaded.
    init(document: Data) throws(ResourceError) {
        let builder = TreeBuilder()
        let parser = XMLParser(data: document)
        parser.delegate = builder
        guard parser.parse(), let root = builder.root else {
            let code = (parser.parserError as NSError?)?.code
            throw ResourceError(
                line: parser.lineNumber > 0 ? parser.lineNumber : nil,
                message: "malformed XML" + (code.map { " (XMLParser error \($0))" } ?? ""))
        }
        self = root
    }

    init(name: String, attributes: [String: String], line: Int) {
        self.name = name
        self.attributes = attributes
        self.line = line
    }
}

private final class TreeBuilder: NSObject, XMLParserDelegate {
    private var open: [MarkupElement] = []
    private(set) var root: MarkupElement?

    func parser(
        _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName: String?,
        attributes: [String: String]
    ) {
        open.append(MarkupElement(name: elementName, attributes: attributes, line: parser.lineNumber))
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        let element = open.removeLast()
        if open.isEmpty {
            root = element
        } else {
            open[open.count - 1].children.append(element)
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if !open.isEmpty { open[open.count - 1].text += string }
    }

    func parser(_ parser: XMLParser, foundCDATA block: Data) {
        if !open.isEmpty { open[open.count - 1].text += String(decoding: block, as: UTF8.self) }
    }
}

extension ClassReference {
    /// The `class` attribute of every `cocoa` element in a scripting definition. An `xi:include` is not followed.
    static func inScriptingDefinition(_ contents: Data) throws(ResourceError) -> [ClassReference] {
        var references: [ClassReference] = []
        func visit(_ element: MarkupElement) {
            for child in element.children {
                if child.name == "cocoa", let written = child.attributes["class"],
                    let name = ClassName(written: written)
                {
                    references.append(
                        ClassReference(
                            name: name, line: child.line, origin: .scriptingDefinition(element: element.name)))
                }
                visit(child)
            }
        }
        visit(try MarkupElement(document: contents))
        return references
    }
}
