// swift-tools-version: 6.2

// The app's own code: the SwiftUI shell (`AppFeature`) and the network probe (`NetworkProbe`).
// Nothing here links the mobile-core binary, so `swift test` runs on the Mac host. The binary and its
// generated Swift live in ../MobileCore (iOS only); the app target in ios/Spectra joins the two.
// Add a module by adding a `.target` (and a matching `.testTarget`) below, then list the test target
// in the scheme in ios/Spectra/project.yml.

import PackageDescription

let package = Package(
    name: "Modules",
    // Keep in sync with the deployment target in ios/Spectra/Configurations/Shared.xcconfig.
    // macOS is listed only so `swift test` works on a Mac without a simulator; there is no Mac app.
    platforms: [
        .iOS(.v18),
        .macOS(.v15),
    ],
    products: [
        .library(name: "AppFeature", targets: ["AppFeature"]),
        .library(name: "NetworkProbe", targets: ["NetworkProbe"]),
    ],
    targets: [
        // MARK: Features (SwiftUI, main-actor isolated by default)

        .target(
            name: "AppFeature",
            dependencies: ["NetworkProbe"],
            swiftSettings: [
                .defaultIsolation(MainActor.self),
            ],
        ),
        .testTarget(
            name: "AppFeatureTests",
            dependencies: ["AppFeature", "NetworkProbe"],
            swiftSettings: [
                .defaultIsolation(MainActor.self),
            ],
        ),

        // MARK: Clients (no UI, nonisolated by default)

        .target(name: "NetworkProbe"),
        .testTarget(
            name: "NetworkProbeTests",
            dependencies: ["NetworkProbe"],
        ),
    ],
    swiftLanguageModes: [.v6],
)

// Settings shared by every module. These match what the Xcode project enables for the app target
// (see ios/Spectra/Configurations/Shared.xcconfig), so code behaves the same wherever it lives.
for target in package.targets {
    target.swiftSettings = (target.swiftSettings ?? []) + [
        // "Approachable concurrency" (Swift 6.2): async functions run on the caller's actor, and
        // conformances inherit the isolation of the type that declares them.
        .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
        .enableUpcomingFeature("InferIsolatedConformances"),
        // Require `any` for existential types and an explicit import for every module whose
        // members are used.
        .enableUpcomingFeature("ExistentialAny"),
        .enableUpcomingFeature("MemberImportVisibility"),
    ]
}
