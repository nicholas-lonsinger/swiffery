// The left build judges the file's code, which the right build does not compile, and so cannot judge: combined, the
// import is judged.
import Portable // expect left: unused-import import of 'Portable' // expect combined: unused-import import of 'Portable'

#if LEFT // expect right: unjudged clause no compilation compiled, until a build that compiles it is combined
// swiffery:ignore - reads a tuple's element on a function's result
func leftCount() -> Int {
    leftPair().count
}

func leftPair() -> (count: Int, name: String) {
    (1, "a")
}
#endif
