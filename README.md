# swiffery

`swiffery scan` reads the index store a build wrote and the first-party source files it compiled, and lists, a section each, the Swift declarations nothing uses; those a release build compiles that only tests, or code only a debug build compiles, reach; the `// swiffery:ignore` directives on code that is used without them; and the `// swiffery:` comments that nothing takes or that spell no directive:

```
swift run swiffery scan --index-store .build/out --root .
swiffery scan --index-store DerivedData/Index.noindex/DataStore --root . --test-module AppTestHost --exclude 'Sources/Generated'
```

Each finding is a line `<path>:<line>:<column>: <what is there>`, a declaration's kind and name or a directive as written, its path relative to `--root`. `swiffery scan --help` describes the options.

`// swiffery:ignore` on a declaration, or `// swiffery:ignore:all` as a file's first comment, makes the code it covers used, with everything that code uses. A store records one build: the scan takes code a build without `DEBUG` set leaves out, with nothing in its place, as code that does not ship.

The scan reads the store as it is, and a store an incremental build wrote can hold the units of files since deleted or moved out of a target: it drops the deleted ones but cannot tell the moved ones apart, so a clean build gives the exact answer. A source file changed since the build fails the scan.

`IndexStoreReader` reads a Swift index store into `Sendable` values, on macOS, Linux and Windows. It loads `libIndexStore` at runtime, by default from the toolchain of the first `swiftc` on `PATH`.

`SourceFacts` reads from one Swift file's text what the store leaves out: declarations with their attributes and `#if` clauses, parameters and whether bodies use them, imports, and `// swiffery:` directives.

`swift test` runs the tests. They compile the sources in each test target's `Fixtures` with that `swiftc` and read the store it writes.
