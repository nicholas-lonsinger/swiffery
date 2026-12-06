public enum Message { // expect: unused enum 'Message'
    case payload(Attachment)
}

// Only `Message.payload` names it, in a reference the store attributes to no declaration.
public struct Attachment {} // expect: unused struct 'Attachment'

public struct Store { // expect: unused struct 'Store'
    public enum Key {
        case first
    }

    // Its signature names `Key` in a reference the store attributes to no declaration.
    public subscript(key: Key) -> Int {
        0
    }
}

// Only an empty extension names it, in a reference the store attributes to no declaration and gives no symbol to.
public struct NamedOnlyByAnEmptyExtension {} // expect: unused struct 'NamedOnlyByAnEmptyExtension'

extension NamedOnlyByAnEmptyExtension {}
