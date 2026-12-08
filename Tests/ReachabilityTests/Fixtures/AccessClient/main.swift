import Access

print(Shown(), Mode(rawValue: 1) as Any)
exercise()
Context.$current.withValue(1) {}
spend(make() + make())
try? risky()
_ = pick(makePick())
let alias: Alias = makeAlias()
if case .carry = makeMessage() {}
_ = anyService().serve()
let refined: [any Refined] = []
_ = Derived()
_ = Settings().level
_ = Registry.shared
print(preferences, theme, summary)
Box<Packed>().pack()
_ = Conformer()
_ = makeShape()
let greeters: [any Greeter] = [English(), Announcer()]
let animal: Animal = Dog()
print(greeters.map { $0.greet() + $0.farewell() }, Named(), animal.sound())
_ = Bike(wheels: 2)
let nodes: [Node] = []
Panel().show()
Panel().dock()
Panel().stack()
_ = Lookup()
_ = Joined.self
_ = Caller()(1, 2)
_ = InheritedLookup()
_ = InheritedCaller()(1, 2)
PackageBox().open()
await staged()
_ = await Pooled()
print(ClientLookup(), ClientCaller(), ClientBuilder.self, ClientPin(), CountedBox().count)
#if os(FreeBSD)
onlyFreeBSD()
#endif

public func clientHelper() {} // expect: redundant-public public function 'clientHelper()'

clientHelper()

// Types that take the members their attributes require from Access, and nothing else: the compiler looks the members
// up from here.
@dynamicMemberLookup
struct ClientLookup: ClientLooksUp {}

@dynamicCallable
struct ClientCaller: ClientCalls {}

@resultBuilder
enum ClientBuilder: ClientBuilds {}

@dynamicMemberLookup
final class ClientPin: ClientMarker {}

// Its property, written without a value, takes its first value from the wrapper's `init()`.
final class CountedBox {
    @Counted var count: Int
}
