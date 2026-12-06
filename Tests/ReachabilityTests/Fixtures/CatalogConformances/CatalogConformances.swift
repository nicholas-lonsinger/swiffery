import Catalog

// A conformance of a type and to a protocol this module does not define, which code uses without naming this module.
extension Book: @retroactive Titled {
    public var title: String {
        ""
    }
}
