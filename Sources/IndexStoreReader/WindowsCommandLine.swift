/// The command line a Windows process is started with, which the C runtime splits back into the program's path and
/// its arguments.
enum WindowsCommandLine {
    /// `executable`, which is a path, followed by each of `arguments`.
    static func make(_ executable: String, _ arguments: [String]) -> String {
        // The C runtime reads the program's path to the next quote, with no escapes.
        "\"\(executable)\"" + arguments.map { " " + quoted($0) }.joined()
    }

    /// `argument` written so that the C runtime reads it back from a command line as one argument.
    static func quoted(_ argument: String) -> String {
        // The C runtime's rules apply to each code unit, whether or not it starts a grapheme cluster.
        let delimiters = " \t\n\u{0B}\"".unicodeScalars
        guard argument.isEmpty || argument.unicodeScalars.contains(where: delimiters.contains) else {
            return argument
        }
        var quoted = String.UnicodeScalarView(["\""])
        var backslashes = 0
        for scalar in argument.unicodeScalars {
            switch scalar {
            case "\\":
                backslashes += 1
                continue
            case "\"":
                quoted.append(contentsOf: repeatElement("\\", count: 2 * backslashes + 1))
            default:
                quoted.append(contentsOf: repeatElement("\\", count: backslashes))
            }
            quoted.append(scalar)
            backslashes = 0
        }
        quoted.append(contentsOf: repeatElement("\\", count: 2 * backslashes))
        quoted.append("\"")
        return String(quoted)
    }
}
