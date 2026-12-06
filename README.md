# swiffery

`swiffery scan` reads the index store a build wrote and the first-party source files it compiled, and lists, a section each, the Swift declarations nothing uses; those a release build may compile that only tests or debug-only code use; those the store gives no verdict on, as code its build did not compile may use them; the parameters of used functions that their bodies do not use; the imports of first-party modules a file does not need; the `// swiffery:ignore` directives that change no other finding; and the `// swiffery:` comments that nothing takes or that are malformed:

```
swift run swiffery scan --index-store .build/out --root .
swiffery scan --index-store DerivedData/Index.noindex/DataStore --root . --test-module AppTestHost --exclude 'Sources/Generated'
```

Each finding is a line `<path>:<line>:<column>: <what is there>`, a declaration's kind and name, a parameter and its function, an import's module, or a directive as written, its path relative to `--root`; one in a resource file has no column, and no line where the file has none. `swiffery scan --help` describes the options.

`// swiffery:ignore` on a declaration or an import, or `// swiffery:ignore:all` as a file's first comment, makes the code it covers used, with everything that code uses, and keeps its parameters out of the report; `// swiffery:ignore:parameters a, b` on a function keeps the parameters it names out. A parameter is never reported when something other than its function fixes the function's signature (it witnesses a requirement, overrides a member or is overridden, code the build did not compile may name it, the compiler calls it, it is an operator, or code takes it as a value), when it is `isolated`, `consuming` or wrapped, when it is how a caller chooses a generic parameter, or when its function's body only calls `fatalError` or `preconditionFailure`.

The scan also reads every first-party `.sdef`, `.plist`, `.xcconfig` and `.pbxproj` file under the root for the classes it names for the system to instantiate, which the scan takes as used, and lists the files it cannot read and the class names no declaration can be matched to.

Every import the scan reports can be deleted, all of them at once, and every module the store compiles still compiles and behaves the same, unless a module is built with library evolution and `InternalImportsByDefault`, whose plain imports the scan takes to load their modules for its clients, or with a bridging header it does not precompile, which leaves no trace in the store. Only an import of a module the store compiles from first-party Swift files, without a Clang module of its own name or a bridging header, is judged, and one is left unreported wherever the store cannot show that nothing needs it: in a file with code no compilation compiled or an `@main` type, that names a member where the store records nothing, or that names a declaration of a module none of its imports brings; for a module that declares an operator, re-exports a module the scan cannot read, or would no longer be loaded by a compilation that loads it now.

A store holds the compilations of one build or more: a module, or a file two targets share, can be compiled more than once, with different flags, and each compilation compiles at most one clause of each `#if` block. Code in a clause whose conditions cannot hold without `DEBUG` set is debug-only, and does not ship. Code in a clause no compilation compiled is unknown: a declaration it names, or that one it names uses, gets no verdict from that store unless compiled code uses it.

One build compiles one platform's and one configuration's code, so a library several platforms build is used by code no single store compiles. `swiffery scan --verdicts <file>` writes everything the scan judged to a file as well, used code included, with its verdict, and `swiffery combine <file>…` prints the report of the scans of a checkout's builds together, in the same sections:

```
swiffery scan --index-store DerivedData/Index.noindex/DataStore --root . --verdicts macos.json
swiffery scan --index-store .build/out --root . --verdicts linux.json
swiffery combine macos.json linux.json
```

A store is scanned where the paths it records exist, and only its verdict file travels. A verdict file names each file relative to the root, so the scans combined must be of one checkout, each given the same directory of it as its root: the checkout's own. A verdict file holds a digest of each file the scan read, line endings aside, and `combine` refuses two files that read one path with different contents; scans that share no path, as of builds of disjoint modules or of different roots, combine without a check. Combined, a declaration takes the most any scan that compiles it shows: used, then used only by tests or debug-only code, then unused, where test or debug-only code that one scan keeps alive and another may ship is used only by tests or debug-only code. One a scan leaves undecided stays undecided until a scan in the set has compiled each clause whose code may use it. A parameter or an import is reported when a scan reports it and no scan that compiles it uses it or could not judge it; one a scan does not judge only because code it did not compile may need it waits, as an undecided declaration does, until a scan in the set has compiled that code. An ignore directive is superfluous when every scan that judged it finds it so. A verdict file holds everything the scan judged, whatever `--exclude` leaves out of its report, and `combine` takes its own `--exclude`. A verdict file names its format, a digest of how a sample of every kind of verdict is encoded, which changes with the shape of the encoding, and `combine` refuses a file of another format than its own.

The scan reads the store as it is, and a store an incremental build wrote can hold the units of files since deleted or moved out of a target: it drops the deleted ones but cannot tell the moved ones apart, so a clean build gives the exact answer. A store that defines a declaration where its source file declares none fails the scan; rebuilding makes them match.

`IndexStoreReader` reads a Swift index store into `Sendable` values, on macOS, Linux and Windows. It loads `libIndexStore` at runtime, by default from the toolchain of the first `swiftc` on `PATH`.

`SourceFacts` reads from one Swift file's text what the store leaves out: declarations with their attributes and `#if` clauses, parameters and whether bodies use them, imports, and `// swiffery:` directives.

`swift test` runs the tests. They compile the sources in each test target's `Fixtures` with that `swiftc` and read the store it writes.
