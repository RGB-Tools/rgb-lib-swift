# RGB Lib Swift bindings

This project builds a Swift library, `RgbLib`, for the [rgb-lib]
Rust library, which is included as a git submodule. The bindings are created by
the [rgb-lib-uniffi] project, which is located inside the rgb-lib submodule.

## Usage

To use the Swift language bindings in your Xcode iOS or MacOS project add
its GitHub repository (https://github.com/RGB-Tools/rgb-lib-swift) and select
one of the release versions.
You may then import and use the `RgbLib` library in your Swift code.

## Build and publish

If you are a maintainer of this project or want to build and publish this
project to your own Github repository use the following steps:

```shell
# Update the submodule
git submodule update --init

# Generate the bindings and FFI ZIP
./generate.sh
```

Building the FFI ZIP requires macOS. To only generate the bindings, which also
works on other systems (e.g. to update them after an rgb-lib update), run:

```shell
./generate.sh --bindings-only
```

Then update the `Package.swift` file with the new expected URL for the ZIP
file and new checksum as shown at the end of the `generate.sh` script.
For example:
```swift
.binaryTarget(
   name: "rgb_libFFI",
   url: "https://github.com/RGB-Tools/rgb-lib-swift/releases/download/0.3.0-beta.7/rgb_libFFI.xcframework.zip",
   checksum: "d3da4d3e24cd3ea2c88ba15a092d6e29b13f96fd116bf7b5a50cb3595eaa8f0e"),
```

Commit the changed `Package.swift` file, then tag the commit with the new
version number.

Finally, create a GitHub release for your new tag and upload the newly created
ZIP to the new GitHub release and publish the release.

Now you can test the new package in Xcode.
If you get an error you might need to reset the Xcode package caches:
`File -> Packages -> Reset Package Caches`.

## Test

The `SmokeTests` class contains a smoke test for the bindings, which exercises
the API with operations requiring no external service (indexer, proxy, ...).
Its purpose is to catch an rgb-lib update breaking the bindings: a native
library that doesn't link or load, a changed or removed API, a broken type or
error conversion. Anything requiring a regtest environment is covered by the
rgb-lib test suite instead.

By default the package uses the xcframework published in the GitHub release.
To test the one built by `./generate.sh` instead, set the
`RGB_LIB_LOCAL_XCFRAMEWORK` environment variable to `1`. To run the test on
macOS:

```shell
RGB_LIB_LOCAL_XCFRAMEWORK=1 swift test
```

To run it on an iOS simulator:

```shell
RGB_LIB_LOCAL_XCFRAMEWORK=1 xcodebuild test -scheme <scheme> \
  -destination 'platform=iOS Simulator,name=<simulator>'
```

The scheme and simulator names depend on the local setup and change with the
Xcode version: `xcodebuild -list` lists the schemes (usually `RgbLib`) and
`xcrun simctl list devices available` lists the simulators.

The test is run in CI on each push and pull request by the `Build` workflow,
on macOS and on the iOS simulator, on both arm64 and x86_64. The workflow also
checks the committed bindings match the rgb-lib submodule.


[rgb-lib]: https://github.com/RGB-Tools/rgb-lib
[rgb-lib-uniffi]: https://github.com/RGB-Tools/rgb-lib/tree/master/bindings/uniffi
