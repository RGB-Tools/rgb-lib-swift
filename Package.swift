// swift-tools-version:5.7
// The swift-tools-version declares the minimum version of Swift required to build this package.

import Foundation
import PackageDescription

// The FFI library is downloaded from the GitHub release by default. Setting
// RGB_LIB_LOCAL_XCFRAMEWORK to 1 makes the package use the one built by
// generate.sh instead, to test it before publishing a release (this is what CI
// does)
let rgbLibFFI: Target
if ProcessInfo.processInfo.environment["RGB_LIB_LOCAL_XCFRAMEWORK"] == "1" {
    rgbLibFFI = .binaryTarget(name: "rgb_libFFI", path: "./rgb_libFFI.xcframework")
} else {
    rgbLibFFI = .binaryTarget(
       name: "rgb_libFFI",
       url: "https://github.com/RGB-Tools/rgb-lib-swift/releases/download/0.3.0-beta.8/rgb_libFFI.xcframework.zip",
       checksum: "dbcf62dce798d184096e50efa41f3a73ceee9e215572ae2b6a77d766229822ea")
}

let package = Package(
    name: "RgbLib",
    platforms: [
        .macOS(.v12),
        .iOS(.v16)
    ],
    products: [
        // Products define the executables and libraries a package produces, and make them visible to other packages.
        .library(
            name: "RgbLib",
            targets: ["rgb_libFFI", "RgbLib"]),
    ],
    dependencies: [
        // Dependencies declare other packages that this package depends on.
        // .package(url: /* package url */, from: "1.0.0"),
    ],
    targets: [
        // Targets are the basic building blocks of a package. A target can define a module or a test suite.
        // Targets can depend on other targets in this package, and on products in packages this package depends on.
        rgbLibFFI,
        // the FFI library is a static Rust library, so the system libraries it
        // depends on need to be linked by the apps using the package
        .target(
            name: "RgbLib",
            dependencies: ["rgb_libFFI"],
            linkerSettings: [
                .linkedLibrary("c++"),
                .linkedLibrary("iconv"),
                .linkedFramework("CoreFoundation"),
                .linkedFramework("Security"),
                .linkedFramework("SystemConfiguration"),
            ]),
        .testTarget(
            name: "RgbLibTests",
            dependencies: ["RgbLib"]),
    ]
)
