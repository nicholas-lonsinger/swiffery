// The subscript's signature names `Key` without a container, which keeps `Key`, and with it `Store`, alive.
public struct Store {
    public enum Key {
        case first // expect: unused enum case 'first'
    }

    public subscript(key: Key) -> Int { // expect: unused subscript 'subscript(_:)'
        0
    }
}

// `Counter` is alive, so its extension's conformance is.
public protocol Tagged {}

extension Counter: Tagged {}
