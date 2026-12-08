# AGENTS.md

## Periphery's source is read, never copied

[Periphery](https://github.com/peripheryapp/periphery) is MIT-licensed, and its source may be read to understand how it does something. None of its code goes into swiffery: no copied code, no line-by-line port, no mirrored structure.

Reading and implementing are done by different agents. One reads the source and writes a plain-prose description of the technique, with no code and none of Periphery's internal identifiers; another, which never sees the source, implements from that description. Running Periphery's binary and reading its output needs no split.
