// Each build compiles one clause, whose code does not need the import, and finds the directive superfluous only because
// of the clause it does not compile; combined, no code needs the import.
import Portable // swiffery:ignore - kept for code to come // expect left: superfluous-ignore // expect right: superfluous-ignore

#if LEFT
func platformName() -> String {
    "left"
}
#else
func platformName() -> String {
    "other"
}
#endif
