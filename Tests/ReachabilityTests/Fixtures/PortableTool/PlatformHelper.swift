// The left build declares the helper here, and the right build calls the one its library declares: only the right build
// needs the import, so the directive that the left build needs keeps nothing out of the combined report.
import Portable // swiffery:ignore - kept for code to come // expect right: superfluous-ignore // expect combined: superfluous-ignore

#if LEFT
func platformHelper() -> Int {
    2
}
#endif

func helped() -> Int {
    platformHelper()
}
