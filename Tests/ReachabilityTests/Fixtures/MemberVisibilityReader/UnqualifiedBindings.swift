import AlmanacExtras
import Catalog // expect: unused-import import of 'Catalog'

// Names the store records nothing at that code binds, in a class whose superclasses the store does not all show.
// swiffery:ignore - names a generic parameter, a local and the error a `catch` binds
final class Register: ManagedBuffer<Int, Int> {
    func describe<Element>(_ element: Element, _ work: () throws -> Void) -> String {
        let local = "\(Element.self)"
        do {
            try work()
        } catch where error is CancellationError {
            return local
        } catch {}
        return local + "\(element)"
    }
}
