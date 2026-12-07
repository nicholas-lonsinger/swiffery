import Crossing
import Exported
import Portable

usedOnTheLeft()
_ = UsedOnTheLeftType()
ignoredAndUsedOnTheLeft()
let taken = takes
_ = taken(3, 4)
_ = Head.self
_ = RightConformer.self
_ = IgnoredConformer.self

struct LeftToolProbe: Probe {
    func probe() -> Int {
        0
    }
}

struct LeftToolHalved: Halved {
    func halve() -> Int {
        0
    }
}

_ = probing(LeftToolProbe())
_ = RightProbed()
_ = halving(LeftToolHalved())
_ = (any Boxed).self
_ = running(Runner())
_ = Settings().mode()
_ = Tally()
makeAny(nil)
_ = MakerBase().make()
_ = InheritsConvenience(label: "left")
_ = SplitHolder().leftOnly()
_ = Holding()
_ = compares()
_ = InheritsPair()
_ = splitting()
_ = yieldType()
_ = Resizer().resize(1, by: 2)

func produced() -> Int {
    let product: Producer.Product = 1
    return product
}

final class Sticker: Labeled {}

extension Ranker {
    func best() -> Rank {
        0
    }
}

let label: Sticker.Label = Sticker().label
_ = Mint.Coin.self
_ = (produced(), label, Ranker().best(), Explicit.Kind.self)

func unusedInLeftTool() {} // expect left: unused function 'unusedInLeftTool()' // expect combined: unused function 'unusedInLeftTool()'

// swiffery: nonsense // expect left: malformed-directive // expect combined: malformed-directive
