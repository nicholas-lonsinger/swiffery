import Shapes

public func makeReport() -> String {
    let square = Square(side: 2)
    return square.describe()
}

public func reportAgain() -> String {
	/* é */ makeReport()
}
