// swift-tools-version: 5.9
// ClipLens — native macOS 14+ offline screen-region OCR utility.
//
// `ClipLensCore` (formatting, settings, language tables, geometry) is
// platform-independent and unit-tested with `swift test` on any host.
// The AppKit / Vision / ScreenCaptureKit app target is macOS-only and
// is assembled by build.sh; it is declared here only on macOS so
// `swift build` works there too.
import PackageDescription

var targets: [Target] = [
    .target(
        name: "ClipLensCore",
        dependencies: [],
        path: "Sources/ClipLensCore"
    ),
    .testTarget(
        name: "ClipLensCoreTests",
        dependencies: ["ClipLensCore"],
        path: "Tests/ClipLensCoreTests"
    ),
]

#if os(macOS)
targets.append(
    .executableTarget(
        name: "ClipLens",
        dependencies: ["ClipLensCore"],
        path: "Sources/ClipLens"
    )
)
#endif

let package = Package(
    name: "ClipLens",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "ClipLensCore", targets: ["ClipLensCore"]),
        #if os(macOS)
        .executable(name: "ClipLens", targets: ["ClipLens"]),
        #endif
    ],
    targets: targets
)
