# AGENTS.md

## A report is a proof

Everything a report lists is something the index store and the source prove, to the contract [docs/reference.md](docs/reference.md) states for its section. What they do not settle is left unjudged, never guessed: a rule that is usually right does not go in.

A false report is a defect at any rate of occurrence. A finding swiffery could prove and does not report is a gap, recorded as an issue.

**The build is the proof of an import.** The import sections list what nothing recorded needs, and a build without the listed imports confirms them. A listed import whose deletion the compiler diagnoses is not a defect, and no rule is added to model how the compiler loads modules or checks interfaces so as to prevent one. A listed import whose deletion builds and changes what the program does is a defect.

## Fixes and tests

- **An issue is a problem statement, never a spec.** Its suggested fix binds nothing; the PR body records the departure and its evidence.
- **A fix changes the rule that let the failure happen.** A special case for the reported shape leaves every shape nobody reported.
- **A cause is named only once it is traced.** Until then a failure, an intermittent one included, is reported as what was observed.
- **A fix for a false report gets one fixture that reproduces it, seen failing against the unfixed code.** The fixtures are compiled by the real compiler, so the expected value is what the compiler does with the source — a deletion is proved by deleting and recompiling — never a value copied from the code under test.

## One current shape

The verdict file, the flags, the report's sections and the ignore spellings have one shape each, the current one. A change to one keeps no synonym and reads no older form; a verdict file another version wrote is refused.

## Dependencies

A Swift package from outside the GitHub organizations `apple`, `swiftlang` and `swift-server` takes the maintainer's explicit sign-off.

## Periphery's source is read, never copied

[Periphery](https://github.com/peripheryapp/periphery) is MIT-licensed, and its source may be read to understand how it does something. None of its code goes into swiffery: no copied code, no line-by-line port, no mirrored structure.

Reading and implementing are done by different agents. One reads the source and writes a plain-prose description of the technique, with no code and none of Periphery's internal identifiers; another, which never sees the source, implements from that description. Running Periphery's binary and reading its output needs no split.

## Git workflow

Changes land as squash merges of pull requests. An AI agent's commit message, and the squash commit body, ends with one `Co-authored-by` trailer per model that wrote part of the change: that model's name and version at its vendor's no-reply address.

A release is the tag `v` followed by `Release.version`.
