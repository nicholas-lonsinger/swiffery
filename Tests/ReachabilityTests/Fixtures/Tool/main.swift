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

print(twinUsed())
print(Kinds().choice, Meter().level, Classy())
print(Car(wheels: 4), Bolt(size: 3))
let containers: [any Container] = []
