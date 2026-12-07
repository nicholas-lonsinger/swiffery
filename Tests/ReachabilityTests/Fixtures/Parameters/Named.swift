// swiffery:ignore:parameters token - its type admits the caller
func guarded(by token: Int, value: Int) -> Int {
    value
}

// swiffery:ignore:parameters value, token - its type admits the caller // expect: superfluous-ignore parameter 'value'
func guardedToo(by token: Int, value: Int) -> Int {
    value
}

class Job {
    func run(mode: Int) {}
}

final class Backup: Job {
    // swiffery:ignore:parameters mode - an override's // expect: superfluous-ignore parameter 'mode'
    override func run(mode: Int) {}
}

// swiffery:ignore:parameters missing - names nothing here // expect: malformed-directive
func namesNoSuchParameter(value: Int) -> Int {
    value
}

// Nothing judges the parameters of a requirement, an enumeration case, an accessor or a local type's member.
protocol Accepting {
    // swiffery:ignore:parameters value - for its witnesses // expect: superfluous-ignore parameter 'value'
    func accept(value: Int)
}

struct Acceptor: Accepting {
    func accept(value: Int) {
        print(value)
    }
}

enum Signal {
    // swiffery:ignore:parameters code - unread // expect: superfluous-ignore parameter 'code'
    case raised(code: Int)
}

struct Dial {
    var level: Int {
        get { 0 }
        // swiffery:ignore:parameters ignored - unread // expect: superfluous-ignore parameter 'ignored'
        set(ignored) {}
    }
}

func takesFromALocalType() -> Int {
    struct Local {
        // swiffery:ignore:parameters value - unread // expect: superfluous-ignore parameter 'value'
        func take(value: Int) -> Int {
            1
        }
    }
    return Local().take(value: 1)
}

#if NEVER_SET
// swiffery:ignore:parameters value - only a build that sets the flag compiles it
func neverCompiled(value: Int) {}
#endif

// Nothing about the parameters of a function that is unused is judged, nor so the names.
// swiffery:ignore:parameters value - for a caller to come
func namedButUnused(value: Int) -> Int { // expect: unused function 'namedButUnused(value:)'
    value
}

// The ignore, judged alone, keeps the parameter out of the report; the name, judged with it in place, changes nothing.
// swiffery:ignore - kept whole
// swiffery:ignore:parameters value - for a caller to come // expect: superfluous-ignore parameter 'value'
func namedAndIgnored(value: Int) -> Int {
    1
}

// A name keeps out only the parameters of the function it is on.
// swiffery:ignore:parameters scale - for a caller to come
func namedScaled(width: Int, scale: Int) -> Int {
    width
}

func unnamedScaled(width: Int, scale: Int) -> Int { // expect: parameter 'scale' of 'unnamedScaled(width:scale:)'
    width
}

// Only an ignore keeps the function used, so a name whose parameter the body does not use is needed while it does.
// swiffery:ignore - called by name at run time
func keepsANamedFunction() -> Int {
    namedAndKeptByAnIgnore(token: 1, value: 2)
}

// swiffery:ignore:parameters token, value - for a caller to come // expect: superfluous-ignore parameter 'value'
func namedAndKeptByAnIgnore(token: Int, value: Int) -> Int {
    value
}
