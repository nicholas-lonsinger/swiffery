public enum Suit: CaseIterable {
    case hearts
    case spades
}

public protocol Enumerable: CaseIterable {} // expect: redundant-public public protocol 'Enumerable'

public enum Weekday: Enumerable {
    case monday
}

public enum Dial {
    case low
}

extension Dial: CaseIterable {}

public enum Tier: Int {
    case bronze = 1
    case silver
}

public enum Signal: Equatable {
    case on
    case off // expect: unused enum case 'off'
}

public func isOn(_ signal: Signal) -> Bool {
    signal == .on
}

public struct Received: Decodable {
    let text: String
}

public struct Sent: Encodable {
    let body: String
    var preview: String { body } // expect: unused instance property 'preview'
}

public struct Renamed: Codable {
    let userName: String

    enum CodingKeys: CodingKey {
        case userName
    }
}

public struct Aliased: Codable {
    let field: Int

    enum Field: CodingKey {
        case field
    }

    typealias CodingKeys = Field
}

public protocol Wire: Codable {} // expect: redundant-public public protocol 'Wire'

public struct Packet: Wire {
    let id: Int
}

public enum Figure: Codable {
    case circle(radius: Double)
}

public struct EncodedByHand: Encodable {
    var unread: Int? // expect: unused instance property 'unread'

    public func encode(to encoder: any Encoder) throws {}
}

public struct DecodedByHand: Decodable {
    enum CodingKeys: CodingKey { // expect: unused enum 'CodingKeys'
        case key
    }

    public init(from decoder: any Decoder) throws {}
}

public struct CodedByHand: Codable {
    var unread: Int? // expect: unused instance property 'unread'

    public init(from decoder: any Decoder) throws {}

    public func encode(to encoder: any Encoder) throws {}
}

public struct DecodedBySynthesis: Codable {
    let written: Int

    enum CodingKeys: CodingKey {
        case written
    }

    public init(from decoder: any Decoder) throws {
        written = 0
    }
}
