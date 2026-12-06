public protocol Shape {
  var area: Double { get }
}

public struct Square: Shape {
  public let side: Double

  public init(side: Double) {
    self.side = side
  }

  public var area: Double { side * side }
}

public struct Circle: Shape {
  public let radius: Double

  public init(radius: Double) {
    self.radius = radius
  }

  public var area: Double { 3.14159 * radius * radius }
}

/// Used by the executable.
public func totalArea(of shapes: [any Shape]) -> Double {
  shapes.reduce(0) { $0 + $1.area }
}

/// Used by nothing.
public func unusedHelper() -> Int {
  42
}

/// Used only by the test target.
func usedOnlyByTests(_ shape: some Shape) -> Bool {
  shape.area > 0
}
