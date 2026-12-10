# Spectra for iOS

The iPhone and iPad app of [Spectra](https://github.com/kaeawc/spectra). It runs the spectra
**mobile-core** engine (Rust, through UniFFI bindings) on the device: packets and app metadata go
in; classified flows, tracker findings and reports come out. The engine's API is described in
spectra's [`docs/design/mobile-core-api.md`](https://github.com/kaeawc/spectra/blob/main/docs/design/mobile-core-api.md).

This first shell creates the engine (its SQLite store in Application Support), shows the core's
version and capabilities and what the engine reports, and has an **Exercise Network** button that
makes real HTTPS requests and replays each connection into the engine (see
[Exercise network](#exercise-network)).

| | |
| --- | --- |
| Toolchain | Xcode 26 (CI uses 26.6), Swift 6 language mode, approachable concurrency |
| Platforms | iOS/iPadOS 18 (iPhone and iPad only) |
| Engine | spectra mobile-core, pinned prerelease `mobile-core-v0.3.0-dev.1`, as a SwiftPM binary target |
| UI & state | SwiftUI, `@Observable` (Swift Observation) |
| Tests | Swift Testing for modules, XCTest for UI tests |
| Project | [XcodeGen](https://github.com/yonaskolb/XcodeGen) + xcconfig files (no `.xcodeproj` in git) |
| Tooling | SwiftFormat, SwiftLint, ShellCheck, actionlint, pinned with [mise](https://mise.jdx.dev) |

The project started from the kaeawc/ios-build template; the watchOS, tvOS and visionOS targets were
removed.

## Getting started

```sh
brew bundle && mise install              # tools; versions pinned in mise.toml
git config core.hooksPath .githooks      # pre-commit lint, regenerate project on checkout/merge
bash scripts/mobile-core/fetch.sh        # Swift bindings of the pinned mobile-core release (needs gh)
bash scripts/ios/xcodegen-generate.sh    # generate ios/Spectra/Spectra.xcodeproj
open ios/Spectra/Spectra.xcodeproj
```

To run on a device, set `DEVELOPMENT_TEAM` in an untracked `Local.xcconfig` (copy
`ios/Spectra/Configurations/Local.xcconfig.example`).

## Project structure

```
ios/
  Modules/                  Local Swift package: the app's own code, host-testable
    Sources/AppFeature/     SwiftUI screen, @Observable AppModel, EngineClient (the engine as the UI sees it)
    Sources/NetworkProbe/   URLSession probe and the packets that replay its connections
  MobileCore/               Local Swift package: the mobile-core binary target + its generated Swift (iOS only)
  Spectra/                  XcodeGen spec (project.yml), xcconfigs, the app target and UI tests
    App/                    @main and LiveEngineClient, the only code that links the engine
scripts/
  mobile-core/              fetch, pin and local-override scripts for the engine
  ios/                      xcodegen-generate, build, test, find-simulator
  lint.sh, format.sh        Run every check / fix formatting
```

## mobile-core

`ios/MobileCore/Package.swift` declares the engine by version: a binary target with the release URL
and checksum of `SpectraMobileCore.xcframework.zip` from a kaeawc/spectra prerelease, and a
`SpectraCore` target that compiles the Swift bindings generated with it. The bindings are fetched,
not committed (`ios/MobileCore/Sources/SpectraCore/Generated/`).

```sh
bash scripts/mobile-core/fetch.sh               # bindings of the pinned release, checked against SHA256SUMS
bash scripts/mobile-core/pin.sh <tag>           # move to another release: tag + checksum, then fetch
```

**Local override.** To build against a local spectra checkout (after `make mobile-bindings-ios`
there):

```sh
bash scripts/mobile-core/use-local.sh ../spectra   # copies target/mobile/ios into ios/MobileCore/LocalBinaries
export SPECTRA_MOBILE_CORE=local                   # the package uses LocalBinaries/ while this is set
bash scripts/ios/xcodegen-generate.sh && bash scripts/ios/build.sh
```

The app shows the core's source (`release` or `local`). `use-local.sh --off` removes the local copy.
SwiftPM accepts a local binary target only inside the package, hence the copy.

The XCFramework has iOS device and simulator slices only, so `ios/Modules` never links it: the app
target's `LiveEngineClient` adapts the generated `Engine` to `AppFeature`'s `EngineClient`, and
`swift test` in `ios/Modules` runs on the Mac.

## Exercise network

The engine takes raw IP packets (`Engine.ingestPacket`), which an app without a packet tunnel never
sees. The button requests `example.com`, `github.com` and `graph.facebook.com` (a tracker host in
the Exodus list) with `URLSession`, then replays each connection into the engine from its
`URLSessionTaskMetrics`: a DNS answer naming the remote address, then a TCP SYN and SYN-ACK (or one
UDP datagram each way for QUIC) between the real local and remote endpoints. The engine names the
flow from the DNS answer and attributes trackers from it, then the report is read again and
persisted.

## Accessibility identifiers

The screen's values carry stable identifiers for UI tests and simulator drivers: `core.version`,
`core.source`, `core.status`, `core.tier`, `core.trackers`, `core.persistence`,
`core.packetCapture`, `core.storePath`, `core.intel`, `stats.<report key>` (for example
`stats.packets`, `stats.flows_active`, `stats.dns_responses`), `engine.flows.count`,
`engine.findings.count`, `engine.finding.<n>`, `engine.flow.<n>`, `engine.refresh`,
`engine.report.unavailable`, `exercise.button`, `exercise.state`, `exercise.result.<host>`,
`exercise.replayed`, `exercise.persisted`. Launched with `--ui-testing`, the probe answers fixed
results instead of using the network; the engine stays real.

## Build and test

```sh
bash scripts/ios/build.sh [iOS|iPadOS] [Debug|Release]   # simulator build
bash scripts/ios/test.sh [iOS|iPadOS]                    # module tests + UI tests on a simulator
UNIT_TESTS_ONLY=true bash scripts/ios/test.sh            # skip the UI tests
(cd ios/Modules && swift test)                           # module tests on the Mac, no simulator
```

## Code quality

```sh
bash scripts/lint.sh     # SwiftFormat (lint), SwiftLint (strict), ShellCheck, actionlint, yamllint, plist/XML, app icons
bash scripts/format.sh   # apply SwiftFormat and SwiftLint auto-fixes
```

## CI

[`.github/workflows/ci.yml`](.github/workflows/ci.yml): Lint (ubuntu), Package tests (`swift test`
in `ios/Modules` on macOS), and Test (iOS, iPadOS), which fetches the pinned bindings, generates the
project, runs module and UI tests on a simulator, and builds Release on iOS.

## License

[MIT](LICENSE).
