# deadwood

`index-probe` prints what a Swift index store holds. `<store>` is the directory that contains `v5`.

```sh
swift build
.build/debug/index-probe summary <store>
.build/debug/index-probe symbol <store> <name> [--exact]
.build/debug/index-probe units <store>
```

`--library <path>` names the `libIndexStore` to read with; by default it is the one beside the toolchain's `swiftc`.

`Fixtures/Basic` is a small package to index. On macOS with Swift 6.4, `swift build --build-tests` there writes its store to `.build/out`, or to `.build/debug/index/store` with `--build-system native`.
