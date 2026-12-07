import Almanac
import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads a member the compiler synthesizes for an actor
func executor(of clerk: Clerk) -> UnownedSerialExecutor {
    clerk.unownedExecutor
}
