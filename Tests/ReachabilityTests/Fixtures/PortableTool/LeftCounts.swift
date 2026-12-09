// The left build compiles the code, where the store records the member it names; the right build does not, and reads
// a member name the store records nothing at, so its code may need the import. Combined, the right build's verdict
// holds the import back.
import Portable // expect left: unused-import import of 'Portable' // expect right: undecided-import import of 'Portable' // expect combined: undecided-import import of 'Portable'

#if LEFT
// swiffery:ignore - counts only on the left
func leftCounts() -> [Int] {
    ["a"].map { $0.count }
}
#endif
