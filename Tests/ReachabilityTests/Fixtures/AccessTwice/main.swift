// Compiled twice: with `TESTING` set, where the import is `@testable`, and without.
#if TESTING
@testable import Access
#else
import Access
#endif

_ = BothWays()
