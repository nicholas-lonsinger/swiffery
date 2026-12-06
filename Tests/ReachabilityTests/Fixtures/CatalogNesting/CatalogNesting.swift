import Catalog

// A type nested in another module's type: its synthesized members' USRs name `Catalog` first.
extension Book {
    public enum Format: String {
        case paper
    }
}
