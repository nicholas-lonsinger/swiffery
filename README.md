# swiffery

swiffery finds unused code in Swift projects, on macOS, Linux and Windows. It reads what a build recorded in its index store, with the source files that build compiled, and reports what nothing needs.

A report is meant to be acted on without checking each line. Everything it lists as unused can be deleted together, and every `public` or `open` it lists can be lowered, and the builds it read still compile; where the store and the source cannot show that, swiffery reports nothing, or lists the declaration as undecided. Imports are the exception: an import it lists is one nothing the build recorded needs, and building without it is the check.

## What it reports

- Declarations nothing uses, and those only tests or debug-only code use.
- Declarations it cannot decide, because code the build did not compile may use them.
- Swift files under the root that no build compiled.
- Parameters a function's body does not use.
- Imports of the project's own modules that nothing the build recorded needs.
- Imports of the project's own modules it cannot decide, because the file holds code whose needs the store does not show.
- `public` and `open` keywords that nothing outside the module needs.
- Classes named in `.sdef`, `.plist`, `.xcconfig` and `.pbxproj` files that match no declaration.
- Its own `// swiffery:` comments that change nothing or are malformed.

## Quick start

1. Get the `swiffery` executable: download it from a release or build it, as [Getting swiffery](#getting-swiffery) describes.
2. Build your project. A debug build by Xcode or `swift build` writes an index store.
3. Scan the store, giving the directory your sources are under as the root:

```
swiffery scan --index-store .build/out --root .
swiffery scan --index-store DerivedData/Index.noindex/DataStore --root . --test-module AppTestHost --exclude 'Sources/Generated'
```

Each finding is one line, `<path>:<line>:<column>: <what is there>`, under the heading of its section:

```
Unused:
Sources/App/Greeter.swift:12:10: instance method 'farewell()'

Used only by tests or debug-only code:
Sources/App/Clock.swift:30:5: initializer 'init(fixed:)'

Unused parameters:
Sources/App/Greeter.swift:20:24: parameter 'style' of 'greet(_:style:)'

Unused imports:
Sources/App/Greeter.swift:2:1: import of 'AppSupport'

Redundant public and open:
Sources/AppSupport/Palette.swift:8:5: public static property 'accent'
```

`swiffery` exits with status 0 when the report lists nothing, 1 when it lists anything, and 2 when it could not run, so a build script can gate on it. `swiffery scan --help` describes every option.

## Keeping what a report lists

A comment on a declaration or an import keeps it, and everything it uses, out of the report:

```swift
// swiffery:ignore - called from a script the scan does not read
func reloadConfiguration() {}
```

`// swiffery:ignore:all` as a file's first comment covers the whole file, and `// swiffery:ignore:parameters a, b` on a function keeps the parameters it names out. A directive that no longer changes the report is itself reported.

## Projects with more than one build

One build compiles one platform's and one configuration's code, so code that only another platform's build uses looks unused to a single scan. Scan each build into a verdict file and combine them; the combined report is the one to gate on:

```
swiffery scan --index-store DerivedData/Index.noindex/DataStore --root . --verdicts macos.json
swiffery scan --index-store .build/out --root . --verdicts linux.json
swiffery combine macos.json linux.json
```

## Reference

[docs/reference.md](docs/reference.md) states what each section claims and every case in which the scan stays silent.

## Getting swiffery

Each [release](../../releases) carries an archive per platform, holding the `swiffery` executable, `LICENSE` and, for Linux and Windows, the licenses of the libraries it carries in `Licenses`, and a `SHA256SUMS` file with each archive's SHA-256:

| Archive | Runs on |
|---|---|
| `swiffery-<tag>-macos-universal.tar.gz` | macOS 12 or later, on Apple silicon and Intel |
| `swiffery-<tag>-linux-x86_64.tar.gz` | Linux on x86_64 |
| `swiffery-<tag>-linux-aarch64.tar.gz` | Linux on aarch64 |
| `swiffery-<tag>-windows-x86_64.zip` | Windows on x86_64 |
| `swiffery-<tag>-windows-arm64.zip` | Windows on arm64 |

In the directory holding `SHA256SUMS` and the archives you downloaded, `shasum -a 256 --check --ignore-missing SHA256SUMS` checks them; `sha256sum` takes the same options. The macOS executable is not notarized.

To build it instead, `swift build -c release` with Swift 6.4 writes it into `.build/release`; on Windows that takes Swift 6.4.4 or later, as earlier Windows compilers crash on it.

## What it needs to run

`swiffery` reads a store with the `libIndexStore` of a Swift toolchain, which Xcode and the toolchains swift.org publishes include: by default that of the first `swiftc` on `PATH`, or the file `--index-store-library` names. It needs, besides, the index store a build wrote, as a debug build by Xcode or `swift build` writes one, and the source files at the paths the store records.

The Linux executables link the Swift standard library and Foundation statically, and load glibc 2.38 or later, `libstdc++` and `libxml2.so.2`, which Ubuntu 24.04's `libxml2` package installs.

The Windows archives hold `swiffery.exe` beside the DLLs of the Swift runtime, Foundation and the Visual C++ runtime it loads, which it finds in its own directory, so keep the archive's files together.

## Acknowledgements

swiffery was inspired by [Periphery](https://github.com/peripheryapp/periphery), which showed how much of a Swift project's unused code an index store can reveal, and its name is a play on Periphery's. swiffery is written from scratch and holds none of Periphery's code.

## License

swiffery is licensed under the [Apache License 2.0](LICENSE). `Sources/CIndexStore/indexstore` holds a header from the LLVM Project, licensed under the Apache License 2.0 with LLVM Exceptions in its `LICENSE.TXT`.

The Linux and Windows release archives carry ICU, which Foundation links, under the Unicode License V3 in [`Licenses/ICU.txt`](Licenses/ICU.txt). The Windows archives also carry the Swift runtime and Foundation DLLs, under the Apache License 2.0 with the Runtime Library Exception in [`Licenses/Swift.txt`](Licenses/Swift.txt), and libxml2, which `FoundationXML.dll` holds, under the MIT license in [`Licenses/libxml2.txt`](Licenses/libxml2.txt).
