# deadwood

`index-probe` prints what a Swift index store holds. `<store>` is the directory that contains `v5`.

```sh
swift build
.build/debug/index-probe summary <store>
.build/debug/index-probe symbol <store> <name> [--exact]
.build/debug/index-probe units <store>
.build/debug/index-probe file <store> <path-suffix> [--line <n>]
.build/debug/index-probe sweep <store> --root-dir <checkout> [--rule <rule> ... | --all-rules] [--report <report>] [--collapse]
```

`sweep` builds a declaration/reference graph from the records of sources under `--root-dir` and prints the declarations its roots do not reach: the top-level code of `main.swift` files, the test content records Swift Testing emits, and whatever the `--rule`s add (`--help` lists them).

`--library <path>` names the `libIndexStore` to read with; by default it is the one beside the toolchain's `swiftc`.

`Fixtures/Basic` is a small package to index. On macOS with Swift 6.4, `swift build --build-tests` there writes its store to `.build/out`, or to `.build/debug/index/store` with `--build-system native`.
