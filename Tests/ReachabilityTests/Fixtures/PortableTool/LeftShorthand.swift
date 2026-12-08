// The left build compiles a member it cannot judge, which the combined report lists; the right build compiles none of
// the file's code.
import Portable

#if LEFT // expect right: unjudged clause no compilation compiled, until a build that compiles it is combined
// swiffery:ignore - reads a tuple's element on a closure's shorthand parameter
private func counts() -> [Int] {
    [(count: 1, name: "a")].map { $0.count } // expect left: unjudged member 'count' of a value whose type is not written, until the type is written // expect combined: unjudged member 'count' of a value whose type is not written, until the type is written
}
#endif
