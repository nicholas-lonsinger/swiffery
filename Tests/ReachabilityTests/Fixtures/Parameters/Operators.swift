// An operator's fixity fixes how many operands it takes.
struct Meters {
    static func + (lhs: Meters, rhs: Meters) -> Meters {
        lhs
    }

    static prefix func - (operand: Meters) -> Meters {
        Meters()
    }
}

infix operator <~>: AdditionPrecedence

func <~> (lhs: Int, rhs: Int) -> Int {
    lhs
}
