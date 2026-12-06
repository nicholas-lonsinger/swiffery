import Library
import XCTest

final class CounterTests: XCTestCase {
    func testIncrement() {
        XCTAssertEqual(Counter().increment(), xctestOnly())
    }
}
