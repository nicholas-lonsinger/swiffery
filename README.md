# deadwood

`index-probe` prints what a Swift index store holds. `<store>` is the directory that contains `v5`.

```sh
swift build
.build/debug/index-probe summary <store>
.build/debug/index-probe symbol <store> <name> [--exact]
.build/debug/index-probe units <store>
.build/debug/index-probe usrs <store> [--root-dir <dir>]
```

`--library <path>` names the `libIndexStore` to read with; by default it is the one beside the toolchain's `swiftc` (on Linux, the first `swiftc` on `PATH` with symlinks resolved, then `../lib/libIndexStore.so`).

`usrs` prints one sorted line per symbol declared in a non-system record: `module`, `usr`, `kind`, `name`, `path:line` of its definition (or declaration), the path relative to `--root-dir`.

`Fixtures/Basic` is a small package to index. On macOS with Swift 6.4, `swift build --build-tests` there writes its store to `.build/out`, or to `.build/debug/index/store` with `--build-system native`. On Linux the default build system writes it to `.build/out` too, and the native one to `.build/<triple>/debug/index/store`.

`Scripts/linux-probe.sh` builds the probe and the fixture in a Linux container with Apple's `container` and prints the fixture's `summary`.
