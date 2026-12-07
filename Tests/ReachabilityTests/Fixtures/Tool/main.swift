import Library
import TwinA

let counter = Counter()
print(counter.increment())

// Top-level code runs this initializer whether or not anything reads the variable.
let warmedUp = warmUp()

print(totalArea([Square(), Triangle()]))
let animal: Animal = Dog()
print(animal.speak(), Report(), Cleanup())

let session = Session()
print(session.name)

print(twinUsed(), twinIgnored(), twinCaller())
print(Kinds().choice, Meter().level, Classy())
print(Car(wheels: 4), Bolt(size: 3))
let containers: [any Container] = []
print(Leaf(k: 1), Suit.self, Weekday.self, Dial.self, Tier.self, isOn(.on))
print(Received.self, Sent.self, Renamed.self, Aliased.self, Packet.self, Figure.self)
print(EncodedByHand.self, DecodedByHand.self, CodedByHand.self, DecodedBySynthesis.self)
print(chain(), Volume().level, Model().count, Adder()(1, 2))
print(Spur(size: 2), buildLocalSubclasses(), usedAnyway(), usedWithIgnoredParameters(value: 1))
