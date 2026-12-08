// Each build compiles one clause, whose code does not need the import, and without the directive would list the clause
// it does not compile as leaving the import unjudged; combined, no code needs the import.
import Portable // swiffery:ignore - kept for code to come

#if LEFT
func platformName() -> String {
    "left"
}
#else
func platformName() -> String {
    "other"
}
#endif
