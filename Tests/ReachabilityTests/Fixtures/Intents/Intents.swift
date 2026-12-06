import AppIntents

// The system finds each intent at run time, and reads the parameters it declares.
struct OpenThing: AppIntent {
    static let title: LocalizedStringResource = "Open"

    @Parameter(title: "Name") var name: String

    var unread = 0 // expect: unused instance property 'unread'

    func perform() async throws -> some IntentResult {
        .result()
    }
}

protocol ThingIntent: AppIntent {}

struct CloseThing: ThingIntent {
    static let title: LocalizedStringResource = "Close"

    func perform() async throws -> some IntentResult {
        .result()
    }
}

struct NotAnIntent { // expect: unused struct 'NotAnIntent'
    var unread = 0
}

class BaseIntent: AppIntent {
    static let title: LocalizedStringResource = "Base"

    required init() {}

    func perform() async throws -> some IntentResult {
        .result()
    }
}

// The system finds it too, as it conforms through its superclass.
final class SubclassIntent: BaseIntent {}
