import XCTest

@testable import Shapes

final class ShapesTests: XCTestCase {
  func testCircleHasArea() {
    XCTAssertTrue(usedOnlyByTests(Circle(radius: 1)))
  }
}
