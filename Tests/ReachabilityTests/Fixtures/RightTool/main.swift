import Crossing
import Exported
import Portable
import TestingAid

aid()
sharedAid()
_ = Twin.self
_ = LeftConformer.self

struct RightToolProbe: Probe {
    func probe() -> Int {
        0
    }
}

_ = probing(RightToolProbe())
_ = LeftProbed()
_ = HalfHalved()
_ = rightCaller()
_ = rightCallerOfMarked()
_ = Box<Int>()
makeDerived()
makeInheriting()
_ = rightReadValue
_ = RightOwned()
_ = UsesWrapper().read()
_ = rightReaderOfDecoded(nil)
_ = chainStart()
_ = FastRunner()
_ = Settings().mode()
_ = Tally()
_ = MadeSub()
_ = ConvenienceBase(count: 1)
_ = callerOfIgnored()
_ = Coded(rawValue: 0)
_ = Iterated.allCases
_ = InheritsPair()
constructsInheritedPair()
_ = resizing(Resizer())
_ = SplitLookup()
_ = readSplitStorage(nil)

#if NEITHER
_ = undecidedOnTheRight()
#endif
