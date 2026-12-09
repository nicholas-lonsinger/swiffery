# swiffery reference

What each section of a report claims, and where the scan stays silent. [README.md](../README.md) is the introduction.

## The report

`swiffery scan` reads the index store a build wrote and the first-party source files it compiled, and lists, a section each, the Swift declarations nothing uses; those a release build may compile that only tests or debug-only code use; those the store gives no verdict on, as code its build did not compile may use them; the first-party Swift files under the root its build did not compile; the parameters of used functions that their bodies do not use; the imports of first-party modules a file does not need; those nothing the store records needs that the store cannot judge, as the file holds code whose needs it does not show; the `public` and `open` keywords nothing outside their declarations' modules needs; the `// swiffery:ignore` directives that change no other finding; and the `// swiffery:` comments that nothing takes or that are malformed.

Each finding is a line `<path>:<line>:<column>: <what is there>`, a declaration's kind and name, a parameter and its function, an import's module, an access keyword with the declaration it is written on, at the keyword, or a directive as written, its path relative to `--root`; one in a resource file has no column, and no line where the file has none, and a Swift file the build did not compile is `<path>: Swift file`. `swiffery scan --help` describes the options.

`swiffery` exits with status 0 when it printed a report that lists nothing, or no report, 1 when it printed one that lists anything, in any section, and 2 when it could not run, its error on standard error, so a build script can gate on it. `swiffery --version` prints its version, and the tag of its release is `v` followed by it.

## Directives and parameters

`// swiffery:ignore` on a declaration or an import, or `// swiffery:ignore:all` as a file's first comment, makes the code it covers used, with everything that code uses, and keeps its parameters and its `public` and `open` out of the report; `// swiffery:ignore:parameters a, b` on a function keeps the parameters it names out. A parameter is never reported when something other than its function fixes the function's signature (it witnesses a requirement, overrides a member or is overridden, code the build did not compile may name it, the compiler calls it or an attribute of its type requires it, it is exposed to Objective-C, it is an operator, or code takes it as a value), when it is `isolated`, `consuming` or wrapped, when it is how a caller chooses a generic parameter, or when its function's body only calls `fatalError` or `preconditionFailure`.

## Resource files

The scan also reads every first-party `.sdef`, `.plist`, `.xcconfig` and `.pbxproj` file under the root for the classes it names for the system to instantiate, which the scan takes as used, and lists the files it cannot read and the class names no declaration can be matched to.

## Swift files no build compiled

It lists each first-party Swift file under the root, a regular file whose name ends in `.swift`, that its store did not compile, and reads nothing in it: a file left out of its target, a test fixture, a plugin's source, a file of a target built with indexing off, of which the store holds no record, or a file only another build compiles, which combining that build's verdict file settles. A package manifest, `Package.swift` or `Package@swift-<version>.swift`, which the package manager compiles as it loads the package and no build compiles into an index store, is not listed, nor is a script, a file whose first line starts with `#!`, after a byte-order mark or none, which `swiftc` accepts only in a program's main file, nor a symbolic link, whose target is judged where it lies.

## Imports

The scan takes a module's plain imports to load their modules for its clients, which those of a module built with library evolution and `InternalImportsByDefault` do not, and a bridging header it does not precompile leaves no trace in the store: what this section says holds of the modules built with neither.

Every import the scan reports can be deleted, all of them at once, and every module the store compiles still compiles, with no warning it did not give, and behaves the same. Only an import of a module the store compiles from first-party Swift files, without a Clang module of its own name or a bridging header, is judged, and not one of the file's own module, nor one marked `@_exported` or `@preconcurrency`. One is left unreported wherever the store cannot show that nothing needs it: for its module, where it or a module it re-exports declares an operator, a precedence group or a type in an extension of another module's type, where it re-exports a module the scan cannot read that the file does not import, or where deleting the import with the others the report reports, and, for one it would list, with those it lists, would unload a module from a compilation that loads it now; for its file, in a file with code no compilation compiled or an `@main` type, that declares, with a type whose modules the compiler can require the file to import and the store does not show, a local struct's stored property, an `@objc` property code the compiler inlines into other modules can use, or a local variable or a closure in such code, the default arguments of what it can call included, though not a closure that is a whole default argument, that names, where the store records nothing, a member of a value whose type the code does not write, of a type the store records nothing of, of a class the store does not show every superclass of, or of a type a dynamic member subscript or a key path may reach it through, or that names a declaration of a module none of its imports brings.

An import left unreported because its file declares something with a type the store does not show, or names a member where the store records nothing, as above, and for no other reason but code no compilation compiled, is listed as undecided: nothing the store records needs it, neither a use nor a type or a conformance the compiler can require the file to import its module for, and the store cannot show that nothing does, as the file holds code whose needs it does not show, in a clause its build compiled or not. That is all the line claims: the file's code may need the import. No other import left unreported is listed: not one in a file with an `@main` type, nor one left unreported for its module, as a build that compiles without it may behave differently, as by running another module's `main()`; not one in a file that names a declaration of a module none of its imports brings, as the store does not show which imports load that module, so the scan cannot tell whether deleting the file's imports would stop it being loaded, and a build can then fail, or succeed and behave differently; and not one left unreported only for code no compilation compiled, which waits for a build that compiles that code, as [Combining builds](#combining-builds) says.

## `public` and `open`

Every `public` or `open` the scan reports can be lowered to `internal`, all of them at once — written `internal` in its place, or deleted where it is written on an extension — and every module the store compiled still compiles, with no warning it did not give. A scan answers for its own build: what only code another build compiles needs, as a module only another platform builds, it does not see, and the scanned tree is the whole world, so a module that a project outside the root imports keeps nothing public for it. A keyword stays wherever the store and the source cannot show that nothing needs it: on a declaration that a module other than its own names without a `@testable` import, itself, through a type witness the compiler infers for it, or through what a macro attached to it writes beside it, as `@TaskLocal` writes `$name`, that code in another language or a file outside the first-party ones names, or that a clause the build did not compile may name; in the interface of a declaration that stays `public` or `package`, a type's global actor and the type a variable's initial value gives it included, the body of an `@inlinable` declaration or the layout of a `@frozen` type; on a witness or an override an exported type requires, a member its attribute requires to be as accessible as its type, the `main()` another module's entry point calls, the type a public extension extends, or an `open` class's superclass and required initializers; on a declaration of a module with a Clang half, one `@_cdecl`, `@_silgen_name` or `@_expose` names to other code, one that `@frozen`, `@_spi`, `@nonexhaustive`, `@backDeployed` or `@_originallyDefinedIn` requires to stay public, one whose setter is `internal` or above, or one in a file with a `public` or `package` import; and on a declaration the scan reports as unused.

## Stores, compilations and `#if` clauses

A store holds the compilations of one build or more: a module, or a file two targets share, can be compiled more than once, with different flags, and each compilation compiles at most one clause of each `#if` block. A declaration in a file compiled more than once is used while one compilation's copy of it is, and each compilation still compiles its own copy: what only one compilation's copy of it calls is used too, only by tests where that compilation is a test module's. Code in a clause whose conditions cannot hold without `DEBUG` set is debug-only, and does not ship. Code in a clause no compilation compiled is unknown: a declaration it names, or that one it names uses, gets no verdict from that store unless compiled code uses it. A scan reads only the names such code spells, so what it uses without spelling the name keeps the verdict compiled code gives it: the method an override in it overrides, a default implementation that a conformance in it takes from an extension of a protocol its protocol refines, a member the compiler calls for it, as `appendInterpolation` for an interpolation or `callAsFunction` for a call of a value, and a member visible to it through another file's import. Combining the verdict file of a build that compiles the clause settles each.

The scan reads the store as it is, and a store an incremental build wrote can hold the units of files since deleted or moved out of a target: it drops the deleted ones but cannot tell the moved ones apart, so a clean build gives the exact answer. A store that defines a declaration where its source file declares none fails the scan; rebuilding makes them match.

## Combining builds

One build compiles one platform's and one configuration's code, so a library several platforms build is used by code no single store compiles. `swiffery scan --verdicts <file>` writes everything the scan judged to a file in place of printing the report, used code included, with its verdict, and `swiffery combine <file>…` prints the report of the scans of a checkout's builds together, in the same sections; of one file, it prints the report that scan would have printed. Combining is then the one step whose status gates the build:

```
swiffery scan --index-store DerivedData/Index.noindex/DataStore --root . --verdicts macos.json
swiffery scan --index-store .build/out --root . --verdicts linux.json
swiffery combine macos.json linux.json
```

A store is scanned where the paths it records exist, and only its verdict file travels. A verdict file names each file relative to the root, so the scans combined must be of one checkout, each given the same directory of it as its root: the checkout's own.

A verdict file holds a digest of each file the scan read, line endings aside, and `combine` refuses two files that read one path with different contents; scans that share no path, as of builds of disjoint modules or of different roots, combine without a check.

A verdict file names each first-party Swift file its scan found under the root and its store did not compile, and `combine` lists one that no scan compiled: as a scan walks into another checkout under the root only where its store compiled a file, scans of one checkout can find different files, and none is refused for it.

Combined, a declaration takes the most any scan that compiles it shows, and what every scan's rules give it besides: used, then used only by tests or debug-only code, then unused, where test or debug-only code that one scan keeps alive and another may ship is used only by tests or debug-only code.

A declaration one build keeps alive is not deleted, so every build that compiles it still compiles its code, which needs what it needs there: what its code refers to, its type, its accessors and deinitializer, the member it overrides, a witness of a conformance its type declares and each witness, with its requirement, the compiler may infer an associated type the code uses from, the superclass initializers a subclass overrides and those its initializers run, the members an attribute of its type requires it to have, as a property wrapper's `wrappedValue` or a `@dynamicMemberLookup` type's `subscript(dynamicMember:)`, a designated initializer of a class or an actor that stores a value it writes no initial value for, the initializer that gives a wrapped property written without an initial value its first value, a type's coding keys, the cases of an enumeration with a raw type.

A verdict file holds each such rule whose kept declaration its scan does not keep alive itself, fired or not, for what its build ships and for everything it compiles, with how alive the scan shows each extension and each declaration only the compiler writes, and `combine` applies every scan's rules to what the scans show together until nothing changes: a conformance only one build compiles keeps its witness on a type only another build's code uses, and everything the combined report lists as unused can be deleted with every build of the set still compiling.

In what ships, a scan's rule holds only for code its build ships, as a module that is tests in one build and shipped in another. One a scan leaves undecided stays undecided until a scan in the set has compiled each clause whose code may use it, and so does what a rule keeps for it.

A parameter or an import is reported when a scan reports it and no scan that compiles it uses it or could not judge it; one a scan does not judge only because code it did not compile may need it waits, as an undecided declaration does, until a scan in the set has compiled that code. An import is undecided when a scan lists it so, and each other scan that compiles it lists it so, reports it, or would but for code it did not compile.

A `public` or `open` is reported when a scan judged it and the rules of no scan in the set keep it: a verdict file holds the keywords its scan keeps whatever else is kept, and every rule by which it keeps one keyword once others are kept, fired or not, and `combine` keeps the least set of keywords that holds every scan's rules, so that a conformance only one build compiles keeps its witness on a type only another build's code names, and every keyword the combined report lists can be lowered with every build of the set still compiling.

An `ignore` or `ignore:all` directive is superfluous when, were it the only directive, the report would list what it lists with none, and it would keep no `public` or `open` the report would list without any; an ignore directive on an import, or a name an `ignore:parameters` directive lists, when, with the `ignore` and `ignore:all` directives and no other, the report would list the same without it.

A verdict file holds what its scan shows with no directive, what its `ignore` and `ignore:all` directives raise of that together and each alone, what each other directive raises, and the keywords each `ignore` and `ignore:all` directive covers apart from what its scan keeps, and the report judges each directive with every scan's verdicts and rules.

A verdict file holds everything the scan judged, so `scan` takes `--exclude` only without `--verdicts`, and `combine` takes its own.

A `--test-module` name must be that of a module of a build the report covers: `scan` printing its report refuses one its store has no module of, and `combine` one that none of the scans given it found, so one list serves every build of a project.

A verdict file names its format, a digest of how a sample of every kind of verdict is encoded, which changes with the shape of the encoding, and the version of swiffery that wrote it, and `combine` refuses a file of another format or version than its own: the files it combines are written by the version that combines them, whose rules its report applies.

## The library modules

`IndexStoreReader` reads a Swift index store into `Sendable` values, on macOS, Linux and Windows. It loads `libIndexStore` at runtime, by default from the toolchain of the first `swiftc` on `PATH`.

`SourceFacts` reads from one Swift file's text what the store leaves out: declarations with their attributes, modifiers, interfaces and `#if` clauses, parameters and whether bodies use them, imports, and `// swiffery:` directives.

## Tests

`swift test` runs the tests. They compile the sources in each test target's `Fixtures` with that `swiftc` and read the store it writes.
