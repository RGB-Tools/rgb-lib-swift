# RGB Lib Swift bindings

This project builds a Swift library, `RgbLib`, for the [rgb-lib]
Rust library, which is included as a git submodule. The bindings are created by
the [rgb-lib-uniffi] project, which is located inside the rgb-lib submodule.

## Usage

To use the Swift language bindings in your Xcode iOS or MacOS project add
its GitHub repository (https://github.com/RGB-Tools/rgb-lib-swift) and select
one of the release versions.
You may then import and use the `RgbLib` library in your Swift code.

## Build

To build the bindings and the FFI ZIP (`rgb_libFFI.xcframework.zip`):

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

## Release

Releases are built and published by CI, so they don't require macOS. If you
are a maintainer of this project, or want to publish it to your own GitHub
repository, use the following steps:

1. Commit the changes to release, such as an rgb-lib submodule update with the
   regenerated bindings, and push them.
2. Run the `Prepare release` workflow on the branch to release, with the new
   version, from the GitHub Actions tab or with:
   ```shell
   gh workflow run prepare-release.yml --ref master -f version=<version>
   ```
   It builds the FFI ZIP and runs the smoke test on it like the `Build`
   workflow, then creates a draft release with the ZIP.
3. Update the binary target URL and checksum in `Package.swift` as shown in the
   draft release description, commit the change, tag the commit with the new
   version and push the commit, then the tag on its own:
   ```shell
   git push origin <version>
   ```
   GitHub runs no workflow when more than 3 tags are pushed at once, so avoid
   `git push --tags`.
4. The `Release` workflow, run on the tag push, checks the tag has the sources
   the ZIP was built from (the rgb-lib submodule, `generate.sh` and the
   bindings) and that `Package.swift` points to the ZIP, then runs the smoke
   test on the tag with the ZIP and, if it passes, publishes the release.
   Once a stable version has been released, versions with a pre-release suffix
   (e.g. `-beta.1`) are published as pre-releases, so they don't replace it as
   the latest release.

If the `Release` workflow fails, delete the tag, fix the problem (running the
`Prepare release` workflow again if the sources changed) and push the tag
again.

Once the release is published, you can test the new package in Xcode.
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

The test is run in CI on macOS and on the iOS simulator, on both arm64 and
x86_64, by the `Build` workflow on each push and pull request and by the
`Release` workflow before publishing a release. The `Build` workflow also
checks the committed bindings match the rgb-lib submodule.


[rgb-lib]: https://github.com/RGB-Tools/rgb-lib
[rgb-lib-uniffi]: https://github.com/RGB-Tools/rgb-lib/tree/master/bindings/uniffi
