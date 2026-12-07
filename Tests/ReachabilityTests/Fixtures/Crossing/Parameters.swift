// A parameter that only the right build's conformance keeps: the left build needs the name, which keeps nothing out of
// the combined report.
public struct Resizer {
    public init() {}

    // swiffery:ignore:parameters factor - for a conformance // expect right: superfluous-ignore parameter 'factor' // expect combined: superfluous-ignore parameter 'factor'
    public func resize(_ value: Int, by factor: Int) -> Int {
        value
    }
}
