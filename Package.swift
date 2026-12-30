// swift-tools-version: 5.9
import PackageDescription

// For `swift test` and for opening ClipLens in Xcode. The app that you install
// is put together by build.sh.
let package = Package(
    name: "ClipLens",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ClipLensCore"),
        .testTarget(name: "ClipLensCoreTests", dependencies: ["ClipLensCore"]),
    ]
)

#if os(macOS)
// Only the core can be built and tested on other systems.
package.targets.append(.executableTarget(name: "ClipLens", dependencies: ["ClipLensCore"]))
#endif
