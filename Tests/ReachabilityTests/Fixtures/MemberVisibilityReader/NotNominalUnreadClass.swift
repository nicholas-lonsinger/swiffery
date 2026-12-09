import AlmanacExtras // expect: undecided-import import of 'AlmanacExtras'
import Catalog // expect: undecided-import import of 'Catalog'

// The store does not show the superclasses of a class of the standard library, which an extension of could declare a
// conformance whose members the compiler synthesizes.
// swiffery:ignore - reads a member the compiler synthesizes for a class no record the scan reads defines
func bufferHash(_ buffer: ManagedBuffer<Int, Int>) -> Int {
    buffer.hashValue
}
