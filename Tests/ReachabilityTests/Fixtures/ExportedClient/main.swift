import Exported

struct Probe: Probing {
    func probe() -> Int {
        0
    }
}

struct Link: Linking {
    func link() -> Int {
        0
    }
}

print(probed(Probe()) + linked(Link()))
