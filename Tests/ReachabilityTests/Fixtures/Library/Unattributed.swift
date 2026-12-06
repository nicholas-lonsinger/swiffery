public enum Message { // expect: unused enum 'Message'
    case payload(Attachment)
}

// The store attributes the reference in `Message.payload` to no declaration.
public struct Attachment {}
