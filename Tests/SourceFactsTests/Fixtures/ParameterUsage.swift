// Every named parameter of a declaration with a body here is used exactly when the index records a reference to it.
// A wrapped parameter's plain name is left out: the index records no occurrence where it is read.

func sink<T>(_ value: T) {}
func take(_ body: () -> Void) { body() }
func take(_ first: () -> Void, second: () -> Void) { first(); second() }
func throwing() throws {}
func next() -> Int? { nil }
enum Shape { case a(Int), b(Int, Int) }
final class Object {}
@propertyWrapper struct Wrapped {
    var wrappedValue: Int
    var projectedValue: Int { wrappedValue }
    init(wrappedValue: Int) { self.wrappedValue = wrappedValue }
}
struct Color: _ExpressibleByColorLiteral {
    init(_colorLiteralRed red: Float, green: Float, blue: Float, alpha: Float) { sink((red, green, blue, alpha)) }
}

// Uses and non-uses.
func plainUse(x: Int) { sink(x) }
func noUse(x: Int) {}
func labeled(label x: Int, _ y: Int) { sink(y) }
func member(x: Int) { sink(x.description) }
func memberNameOnly(x: Int, y: String) { sink(y.count) }
func argumentLabelOnly(x: Int) { labeled(label: 1, 2) }
func literalOnly(x: Int) { sink("x") }
func interpolation(x: Int) { sink("\(x)") }
func nestedInterpolation(x: Int) { sink("a\("b\(x)")") }
func keyPathComponent(x: Int) { sink(\Shape.self) }
func keyPathSubscript(x: Int) { sink(\[Int].[x]) }
func inoutAssigned(x: inout Int) { x = 1 }
func inoutPassed(x: inout Int, y: inout Int) {
    func bump(_ value: inout Int) { value += 1 }
    bump(&x)
}
func macroArgument(x: Float, y: Float) { let _: Color = #colorLiteral(red: x, green: 0, blue: 0, alpha: 1) }

// Shadowing by local bindings.
func shadowedByLet(x: Int) { let x = 1; sink(x) }
func letFromItself(x: Int) { let x = x + 1; sink(x) }
func useThenShadow(x: Int) { sink(x); let x = 2; sink(x) }
func tupleShadow(x: Int) { let (x, y) = (1, 2); sink((x, y)) }
func laterLocal(x: Int) {
    func early() { sink(x) }
    early()
    let x = 2
    sink(x)
}
func localFunctionShadows(x: Int) {
    sink(x())
    func x() -> Int { 1 }
}
func localType(x: Int) {
    struct Local {
        var x = 0
        func read() -> Int { x }
    }
    sink(Local().read())
}
func asyncLet(x: Int) async { async let y = x; sink(await y) }
func packs<each T>(x: repeat each T, y: repeat each T) { repeat sink(each x) }
func backticked(`x`: Int) { sink(x) }
func backtickedUse(x: Int) { sink(`x`) }
func keyword(`class`: Int, `func`: Int) { sink(`class`) }

// Conditions.
func ifLet(x: Int?) { if let x { sink(x) } }
func ifLetFromItself(x: Int?) { if let x = x { sink(x) } }
func ifLetOther(x: Int?) { if let x = next() { sink(x) } }
func ifLetReachesNoElse(x: Int?) { if let x = next() { sink(x) } else { sink(x) } }
func guardLet(x: Int?) { guard let x else { return }; sink(x) }
func guardLetOther(x: Int?) { guard let x = next() else { return }; sink(x) }
func guardElseSeesOuter(x: Int?) { guard let x = next() else { sink(x); return }; sink(x) }
func whileLet(x: Int?) { while let x { sink(x); break } }
func whileLetOther(x: Int?) { while let x = next() { sink(x) } }
func ifCaseBinding(x: Int, v: Int?) { if case let .some(x) = v { sink(x) } }
func ifCaseExpression(x: Int, v: Int?) { if case .some(x) = v {} }
func ifCaseOptional(x: Int, v: Int?) { if case x? = v {} }

// Patterns.
func forOver(x: [Int]) { for x in x { sink(x) } }
func forShadows(x: Int, xs: [Int]) { for x in xs { sink(x) } }
func forCase(x: Int, xs: [Int?]) { for case let x? in xs { sink(x) } }
func forWhere(x: Int, xs: [Int]) { for y in xs where y > x { sink(y) } }
func switchExpression(x: Int, v: Int) { switch v { case x: break; default: break } }
func switchMember(x: Int, v: Shape) { switch v { case .a(x): break; default: break } }
func switchRange(x: Int, v: Int) { switch v { case ..<x: break; default: break } }
func switchBinding(x: Int, v: Shape) { switch v { case .a(let x): sink(x); default: break } }
func switchLetOuter(x: Int, v: Shape) { switch v { case let .b(x, y) where x > y: sink(x); default: break } }
func switchWhere(x: Int, v: Int) { switch v { case let y where y > x: sink(y); default: break } }
func catchBinding(x: Int) { do { try throwing() } catch let x { sink(x) } }
func implicitError(error: Int) { do { try throwing() } catch { sink(error) } }
func doBody(x: Int) { do { sink(x) } }

// A use after each construct that scopes a name.
func afterFor(x: Int, xs: [Int]) { for x in xs { sink(x) }; sink(x) }
func afterCatch(x: Int) { do { try throwing() } catch let x { sink(x) }; sink(x) }
func afterImplicitError(error: Int) { do { try throwing() } catch { sink(error) }; sink(error) }
func afterCase(x: Int, v: Int?) { switch v { case let x?: sink(x); default: break }; sink(x) }
func laterCase(x: Int, v: Int?) { switch v { case let x?: sink(x); case nil: sink(x) } }
func afterIf(x: Int, y: Int?) { if let x = y { sink(x) }; sink(x) }
func afterIfBodies(x: Int, y: Bool) { if y { let x = 1; sink(x) } else { let x = 2; sink(x) }; sink(x) }
func afterGuardElse(x: Int, y: Int?) { guard let z = y else { let x = 1; sink(x); return }; sink((z, x)) }
func afterWhile(x: Int, y: Int?) { while let x = y { sink(x); break }; sink(x) }
func afterRepeat(x: Int) { repeat { let x = 1; sink(x) } while false; sink(x) }
func afterClosureParameter(x: Int) { let f = { (x: Int) in sink(x) }; f(1); sink(x) }
func afterClosureBody(x: Int) { take { let x = 1; sink(x) }; sink(x) }
func afterDo(x: Int) { do { let x = 1; sink(x) }; sink(x) }
func afterNestedFunction(x: Int) { func g(x: Int) { sink(x) }; g(x: 1); sink(x) }
func afterNestedFunctionBody(x: Int) { func g() { let x = 1; sink(x) }; g(); sink(x) }
func afterDefer(x: Int) { defer { let x = 1; sink(x) }; sink(x) }

// Closures.
func closure(x: Int) { take { sink(x) } }
func nestedClosures(x: Int) { take { take { sink(x) } } }
func multipleTrailing(x: Int, y: Int) { take { sink(x) } second: { sink(y) } }
func closureParameter(x: Int) { let f = { (x: Int) in sink(x) }; f(1) }
func closureShorthand(x: Int) { let f: (Int) -> Void = { x in sink(x) }; f(1) }
func capture(x: Int) { take { [x] in sink(x) } }
func weakCapture(x: Object) { take { [weak x] in sink(x) } }
func captureInitializer(x: Int) { take { [y = x] in sink(y) } }
func captureShadows(x: Int) { take { [x = 1] in sink(x) } }
func deferred(x: Int) { defer { sink(x) } }

// Members, accessors and wrappers.
struct Members {
    var x = 0
    init(x: Int) { self.x = x }
    init(other x: Int, unused: Int) { self.x = 0; sink(x) }
    func selfMember(x: Int) { sink(self.x) }
    func bare(x: Int) { sink(x) }
    var computed: Int {
        get { x }
        set(value) { x = value }
    }
    var ignoredSetter: Int {
        get { x }
        set(value) {}
    }
    var observed = 0 {
        didSet(old) { sink(old) }
    }
    static func +++ (lhs: Members, rhs: Members) -> Members { lhs }
    static prefix func --- (operand: Members) -> Members { operand }
}
infix operator +++
prefix operator ---
func implicitNewValue(newValue: Int) {
    var local: Int {
        get { 0 }
        set { sink(newValue) }
    }
    local = 1
}
func implicitOldValue(oldValue: Int) {
    var local = 0 {
        didSet { sink(oldValue) }
    }
    local = 1
}
func wrapperProjection(@Wrapped x: Int) { sink($x) }
func wrapperStorage(@Wrapped x: Int) { sink(_x) }
