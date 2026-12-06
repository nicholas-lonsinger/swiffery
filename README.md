# swiffery

`swiffery scan` lists the Swift declarations of a build that nothing uses, then those only tests reach, from the index store the build wrote:

```
swift run swiffery scan --index-store .build/out --root .
swiffery scan --index-store DerivedData/Index.noindex/DataStore --root . --test-module AppTestHost --exclude 'Sources/Generated'
```

Each finding is a line `<path>:<line>:<column>: <kind> '<name>'`, its path relative to `--root`. `swiffery scan --help` describes the options.

The scan reads the store as it is, and a store an incremental build wrote can hold the units of files since deleted or moved out of a target: it drops the deleted ones but cannot tell the moved ones apart, so a clean build gives the exact answer.

`IndexStoreReader` reads a Swift index store into `Sendable` values, on macOS, Linux and Windows. It loads `libIndexStore` at runtime, by default from the toolchain of the first `swiftc` on `PATH`.

`SourceFacts` reads from one Swift file's text what the store leaves out: declarations with their attributes and `#if` clauses, parameters and whether bodies use them, imports, and `// swiffery:` directives.

`swift test` runs the tests. They compile the sources in each test target's `Fixtures` with that `swiftc` and read the store it writes.
