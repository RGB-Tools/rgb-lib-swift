#!/usr/bin/env bash

set -euo pipefail

RGBLIBFFI_PATH="./rgb-lib/bindings/uniffi"
MANIFEST_PATH=(--manifest-path "$RGBLIBFFI_PATH/Cargo.toml")
XCFRAMEWORK_PATH="rgb_libFFI.xcframework"
PROFILE="release"

# keep in sync with the platforms in Package.swift
MACOS_DEPLOYMENT_TARGET="12.0"
IOS_DEPLOYMENT_TARGET="16.0"

# --bindings-only only generates the Swift bindings, which also works outside
# of macOS, e.g. to update them after an rgb-lib update
BINDINGS_ONLY=false
case "${1:-}" in
  "") ;;
  --bindings-only) BINDINGS_ONLY=true ;;
  *)
    echo "usage: $0 [--bindings-only]" >&2
    exit 2
    ;;
esac

# generates the bindings with the given bindgen command. Formatting is disabled
# so the bindings are the same wherever they're generated, which allows CI to
# check the committed ones are up to date
generate_bindings() {
  echo "Generating Swift bindings..."
  "$@" generate $RGBLIBFFI_PATH/src/rgb-lib.udl \
    --language swift --no-format --out-dir ./Sources/RgbLib
  mv Sources/RgbLib/rgb_lib.swift Sources/RgbLib/RgbLib.swift
}

if [ "$BINDINGS_ONLY" = true ]; then
  generate_bindings cargo run "${MANIFEST_PATH[@]}" --bin rgb-lib-uniffi-bindgen
  # the header and modulemap are only needed to assemble the xcframework
  rm Sources/RgbLib/rgb_libFFI.h Sources/RgbLib/rgb_libFFI.modulemap
  exit 0
fi

rm -rf "${XCFRAMEWORK_PATH:?}"/*/

echo "Installing/updating rust components..."
rustup target add aarch64-apple-ios x86_64-apple-ios aarch64-apple-ios-sim
rustup target add aarch64-apple-darwin x86_64-apple-darwin

echo "Building rgb-lib uniffi libs for Apple targets..."
TARGET_TRIPLES=(
  "x86_64-apple-darwin"
  "aarch64-apple-darwin"
  "x86_64-apple-ios"
  "aarch64-apple-ios"
  "aarch64-apple-ios-sim"
)
for target in "${TARGET_TRIPLES[@]}"; do
  echo "Build rgb-lib uniffi lib for target $target"
  # clang also reads the deployment targets from the environment and then
  # builds C code compiled without explicit target flags (e.g. the aws-lc build
  # checks) for that platform, so the iOS one is only set for the device lib.
  # The simulator libs keep the rust default, which is older and so works with
  # the package one
  case "$target" in
    *-apple-darwin)
      target_env=(MACOSX_DEPLOYMENT_TARGET="$MACOS_DEPLOYMENT_TARGET")
      ;;
    aarch64-apple-ios)
      target_env=(
        IPHONEOS_DEPLOYMENT_TARGET="$IOS_DEPLOYMENT_TARGET"
        CFLAGS_aarch64_apple_ios="-mios-version-min=$IOS_DEPLOYMENT_TARGET"
        CXXFLAGS_aarch64_apple_ios="-mios-version-min=$IOS_DEPLOYMENT_TARGET"
      )
      ;;
    *)
      target_env=()
      ;;
  esac
  # the expansion handles the empty array with set -u on bash 3 (macOS)
  env ${target_env[@]+"${target_env[@]}"} \
    cargo build "${MANIFEST_PATH[@]}" --target "$target" --profile "$PROFILE"
done

# the bindings are generated with the bindgen tool built along with the lib for
# this machine, which avoids building all the dependencies once more
HOST_TARGET=$(rustc -vV | sed -n 's/^host: //p')
generate_bindings "$RGBLIBFFI_PATH/target/$HOST_TARGET/$PROFILE/rgb-lib-uniffi-bindgen"

echo "Create lipo static libs for ios-sim to support M1"
mkdir -p $RGBLIBFFI_PATH/target/lipo-ios-sim/$PROFILE
lipo $RGBLIBFFI_PATH/target/aarch64-apple-ios-sim/$PROFILE/librgblibuniffi.a \
  $RGBLIBFFI_PATH/target/x86_64-apple-ios/$PROFILE/librgblibuniffi.a -create \
  -output $RGBLIBFFI_PATH/target/lipo-ios-sim/$PROFILE/librgblibuniffi.a

echo "Create lipo static libs for macos to support M1"
mkdir -p $RGBLIBFFI_PATH/target/lipo-macos/$PROFILE
lipo $RGBLIBFFI_PATH/target/aarch64-apple-darwin/$PROFILE/librgblibuniffi.a \
  $RGBLIBFFI_PATH/target/x86_64-apple-darwin/$PROFILE/librgblibuniffi.a -create \
  -output $RGBLIBFFI_PATH/target/lipo-macos/$PROFILE/librgblibuniffi.a

XCFRAMEWORK_LIBS=("ios-arm64" "ios-arm64_x86_64-simulator" "macos-arm64_x86_64")
for lib in "${XCFRAMEWORK_LIBS[@]}"; do
    framework="$XCFRAMEWORK_PATH/$lib/rgb_libFFI.framework"
    headers="$framework/Headers"
    modules="$framework/Modules"
    mkdir -p "$headers" "$modules"
    cp Sources/RgbLib/rgb_libFFI.h "$headers/"

    cat << EOF > "$headers/rgb_libFFI-umbrella.h"
// This is the "umbrella header" for our combined Rust code library.
// It needs to import all of the individual headers.

#import "rgb_libFFI.h"
EOF

    cat << EOF > "$modules/module.modulemap"
framework module rgb_libFFI {
  umbrella header "rgb_libFFI-umbrella.h"

  export *
  module * { export * }
}
EOF

done

echo "Copy librgblibuniffi.a files to $XCFRAMEWORK_PATH/rgb_libFFI"
cp $RGBLIBFFI_PATH/target/aarch64-apple-ios/$PROFILE/librgblibuniffi.a $XCFRAMEWORK_PATH/ios-arm64/rgb_libFFI.framework/rgb_libFFI
cp $RGBLIBFFI_PATH/target/lipo-ios-sim/$PROFILE/librgblibuniffi.a $XCFRAMEWORK_PATH/ios-arm64_x86_64-simulator/rgb_libFFI.framework/rgb_libFFI
cp $RGBLIBFFI_PATH/target/lipo-macos/$PROFILE/librgblibuniffi.a $XCFRAMEWORK_PATH/macos-arm64_x86_64/rgb_libFFI.framework/rgb_libFFI

# remove unneed .h and .modulemap files
rm Sources/RgbLib/rgb_libFFI.h
rm Sources/RgbLib/rgb_libFFI.modulemap

if test -f "$XCFRAMEWORK_PATH.zip"; then
    echo "Remove old $XCFRAMEWORK_PATH.zip"
    rm $XCFRAMEWORK_PATH.zip
fi

# zip package directory into a bundle for distribution
zip -9 -r $XCFRAMEWORK_PATH.zip $XCFRAMEWORK_PATH

# compute $XCFRAMEWORK_PATH.zip checksum
echo checksum:
swift package compute-checksum $XCFRAMEWORK_PATH.zip
