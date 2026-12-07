import Catalog // expect: unused-import import of 'Catalog'

// swiffery:ignore - reads the elements of tuple expressions
func tupleExpressionCount() -> Int {
    let pair = (count: 1, name: "a")
    return pair.count + (count: 2, name: "b").count
}
