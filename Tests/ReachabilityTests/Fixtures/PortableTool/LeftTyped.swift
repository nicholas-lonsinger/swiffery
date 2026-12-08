// `LeftShorthand` with the type of the closure's parameter written.
import Portable // expect left: unused-import import of 'Portable' // expect combined: unused-import import of 'Portable'

#if LEFT // expect right: unjudged clause no compilation compiled, until a build that compiles it is combined
// swiffery:ignore - reads a tuple's element on a closure's parameter whose type is written
private func counts() -> [Int] {
    [(count: 1, name: "a")].map { (pair: (count: Int, name: String)) in pair.count }
}
#endif
