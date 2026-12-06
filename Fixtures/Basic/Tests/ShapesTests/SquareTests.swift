import Testing

@testable import Shapes

@Suite struct SquareTests {
  @Test func squareHasArea() {
    #expect(Square(side: 2).area == 4)
  }
}
