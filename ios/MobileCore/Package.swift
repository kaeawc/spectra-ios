// swift-tools-version: 6.2

// The spectra mobile-core engine, consumed by version: `SpectraMobileCore` is the XCFramework from a
// pinned kaeawc/spectra prerelease, and `SpectraCore` compiles the Swift bindings generated with it
// (Sources/SpectraCore/Generated/SpectraMobileCore.swift, fetched, never committed).
//
//   bash scripts/mobile-core/fetch.sh            # the pinned release's Swift bindings
//   bash scripts/mobile-core/pin.sh <tag>        # move to another release: tag + checksum below
//   bash scripts/mobile-core/use-local.sh [dir]  # copy a local spectra build into LocalBinaries/
//   bash scripts/mobile-core/use-local.sh --off  # remove it again
//
// The release is the default. SPECTRA_MOBILE_CORE=local in the environment of the build (xcodebuild,
// or Xcode launched from that shell) switches to the local copy in LocalBinaries/ (untracked). The
// switch is the environment, not the presence of LocalBinaries/: SwiftPM caches a manifest's
// evaluation by its contents and environment, so a file check would go stale.
//
// iOS only: the XCFramework has device and simulator slices, no macOS one.

import PackageDescription

// MARK: Pinned release — scripts/mobile-core/pin.sh rewrites these two lines.

let releaseTag = "mobile-core-v0.3.0-dev.1"
let releaseChecksum = "424ed7f1cbc1e8273ac1a7d546c0c942aeaf07f7143bddd83932bc6fdb922973"

// MARK: Local override

// SwiftPM reads a local binary target only from inside the package, so use-local.sh copies it here.
let localFramework = "LocalBinaries/SpectraMobileCore.xcframework"
let useLocal = Context.environment["SPECTRA_MOBILE_CORE"] == "local"

let binary: Target = useLocal
    ? .binaryTarget(name: "SpectraMobileCore", path: localFramework)
    : .binaryTarget(
        name: "SpectraMobileCore",
        url: "https://github.com/kaeawc/spectra/releases/download/\(releaseTag)/SpectraMobileCore.xcframework.zip",
        checksum: releaseChecksum,
    )

let package = Package(
    name: "MobileCore",
    platforms: [
        .iOS(.v18),
    ],
    products: [
        .library(name: "SpectraCore", targets: ["SpectraCore"]),
    ],
    targets: [
        binary,
        .target(
            name: "SpectraCore",
            dependencies: ["SpectraMobileCore"],
            swiftSettings: useLocal ? [.define("SPECTRA_MOBILE_CORE_LOCAL")] : [],
        ),
    ],
    // UniFFI's generated Swift targets the Swift 5 language mode.
    swiftLanguageModes: [.v5],
)
