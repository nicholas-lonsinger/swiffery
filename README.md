# swiffery

`IndexStoreReader` reads a Swift index store into `Sendable` values, on macOS, Linux and Windows. It loads `libIndexStore` at runtime, by default from the toolchain of the first `swiftc` on `PATH`.

`SourceFacts` reads from one Swift file's text what the store leaves out: declarations with their attributes and `#if` clauses, parameters and whether bodies use them, imports, and `// swiffery:` directives.

`swift test` runs the tests. They compile the sources in `Tests/IndexStoreReaderTests/Fixtures` with that `swiftc` and read the store it writes.
