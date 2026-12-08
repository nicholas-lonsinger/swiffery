import LedgerConformances // expect: unused-import import of 'LedgerConformances'

// `Codable`, a typealias of the standard library, names protocols, whose conformances a type inheriting them uses none
// of.
// swiffery:ignore - inherits a typealias of another module
struct Coded: Codable {
    var count = 1
}
