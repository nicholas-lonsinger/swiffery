# swiffery

`swiffery scan` reads the index store a build wrote and the first-party source files it compiled, and lists, a section each, the Swift declarations nothing uses; those a release build may compile that only tests or debug-only code use; those the store gives no verdict on, as code its build did not compile may use them; the `// swiffery:ignore` directives that change no other finding; and the `// swiffery:` comments that nothing takes or that are malformed:

```
swift run swiffery scan --index-store .build/out --root .
swiffery scan --index-store DerivedData/Index.noindex/DataStore --root . --test-module AppTestHost --exclude 'Sources/Generated'
```

Each finding is a line `<path>:<line>:<column>: <what is there>`, a declaration's kind and name or a directive as written, its path relative to `--root`; one in a resource file has no column, and no line where the file has none. `swiffery scan --help` describes the options.

`// swiffery:ignore` on a declaration, or `// swiffery:ignore:all` as a file's first comment, makes the code it covers used, with everything that code uses.

The scan also reads every first-party `.sdef`, `.plist`, `.xcconfig` and `.pbxproj` file under the root for the classes it names for the system to instantiate, which the scan takes as used, and lists the files it cannot read and the class names no declaration can be matched to.

A store records one build, which compiled at most one clause of each `#if` block. Code in a clause whose conditions cannot hold without `DEBUG` set is debug-only, and does not ship. Code in a clause the build did not compile is unknown: a declaration it names, or that one it names uses, gets no verdict from that store unless compiled code uses it.

The scan reads the store as it is, and a store an incremental build wrote can hold the units of files since deleted or moved out of a target: it drops the deleted ones but cannot tell the moved ones apart, so a clean build gives the exact answer. A store that defines a declaration where its source file declares none fails the scan; rebuilding makes them match.

`IndexStoreReader` reads a Swift index store into `Sendable` values, on macOS, Linux and Windows. It loads `libIndexStore` at runtime, by default from the toolchain of the first `swiftc` on `PATH`.

`SourceFacts` reads from one Swift file's text what the store leaves out: declarations with their attributes and `#if` clauses, parameters and whether bodies use them, imports, and `// swiffery:` directives.

`swift test` runs the tests. They compile the sources in each test target's `Fixtures` with that `swiftc` and read the store it writes.
