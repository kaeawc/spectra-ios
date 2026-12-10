# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Spectra for iPhone and iPad: a SwiftUI shell around the spectra mobile-core engine (Rust, UniFFI
bindings, consumed as a pinned SwiftPM binary target). README.md is the user-facing guide; this file
is the short version for agents.

## Common Commands

### Setup
```bash
brew bundle && mise install            # tools; versions pinned in mise.toml
git config core.hooksPath .githooks    # pre-commit lint, regenerate project on checkout/merge
bash scripts/mobile-core/fetch.sh      # Swift bindings of the pinned mobile-core release (untracked)
bash scripts/ios/xcodegen-generate.sh  # generate ios/Spectra/Spectra.xcodeproj (never committed)
```

### mobile-core
```bash
bash scripts/mobile-core/pin.sh <tag>          # pin another kaeawc/spectra prerelease (tag + checksum)
bash scripts/mobile-core/use-local.sh <spectra> # copy a local build into ios/MobileCore/LocalBinaries
SPECTRA_MOBILE_CORE=local bash scripts/ios/build.sh  # build against that local copy
```

### Build and test (platform: iOS | iPadOS, default iOS)
```bash
bash scripts/ios/build.sh [platform] [Debug|Release]  # simulator build
bash scripts/ios/test.sh [platform]                   # module tests + UI tests on a simulator
UNIT_TESTS_ONLY=true bash scripts/ios/test.sh         # skip UI tests
(cd ios/Modules && swift test)                        # module tests on the Mac host, no simulator
```

### Lint and format
```bash
bash scripts/lint.sh    # everything CI's Lint job runs
bash scripts/format.sh  # SwiftFormat + SwiftLint --fix
```

## Architecture

- **`ios/Modules`** — local Swift package with the app's own code; never links the engine, so it tests on the Mac:
  - `AppFeature` — the one screen (`AppView`), the `@Observable` `AppModel`, and `EngineClient` (struct of
    closures: the engine as the UI sees it) with plain report types; `.defaultIsolation(MainActor.self)`.
    `AppEnvironment.probe()` answers fixed probe results for `--ui-testing`.
  - `NetworkProbe` — `NetworkProbe` (URLSession requests + `URLSessionTaskMetrics`) and `SyntheticPackets`,
    which replays an observed connection into the engine as a DNS answer + TCP SYN/SYN-ACK (or QUIC datagrams).
- **`ios/MobileCore`** — local Swift package, iOS only: `SpectraMobileCore` binary target (pinned release URL +
  checksum; `SPECTRA_MOBILE_CORE=local` switches to `LocalBinaries/`) and `SpectraCore`, which compiles the
  fetched `Generated/SpectraMobileCore.swift` (Swift 5 mode) plus `MobileCoreBuild` (tag, source).
- **`ios/Spectra`** — XcodeGen spec (`project.yml`) and the app shell:
  - `Spectra` target (iOS: iPhone + iPad). `LiveEngineClient` builds the `Engine` (store in Application
    Support) and maps the generated types to `AppFeature`'s; it is the only code importing `SpectraCore`.
  - `SpectraUITests`: XCTest UI tests; the app is launched with `--ui-testing`.
  - Scheme `Spectra` lists the package test targets (`package: Modules/<Name>Tests`); add new test targets there.
- **Build settings** live in `ios/Spectra/Configurations/*.xcconfig` (`settingPresets: targets` keeps
  XcodeGen out of project-level settings). Identity (`APP_NAME`, `BUNDLE_ID_PREFIX`, ...) is in `Shared.xcconfig`.
  The deployment target there must match `platforms` in both `Package.swift` files.
- **Swift settings** (same in Package.swift and Shared.xcconfig): Swift 6 language mode, approachable
  concurrency (`NonisolatedNonsendingByDefault`, `InferIsolatedConformances`), `ExistentialAny`,
  `MemberImportVisibility` (every module whose members you use needs an explicit `import`).
- **Tests**: Swift Testing (`@Test`, `#expect`, raw-identifier names) for modules; XCTest only for UI tests.

## CI (`.github/workflows/ci.yml`)

- **Lint** (ubuntu): `scripts/lint.sh` with mise-installed tools (`swiftlint-static` on Linux).
- **Package tests** (macos-26): `swift test` in `ios/Modules`.
- **Test** matrix (macos-26, Xcode `XCODE_VERSION`): iOS, iPadOS — fetch the mobile-core bindings, generate
  project, `scripts/ios/test.sh <platform>`; iOS also builds Release. xcresult + crash logs uploaded on failure.
- Renovate (`.github/renovate.json`) updates Package.swift, GitHub Actions and mise.toml. Xcode is bumped by hand.

## Code Style
- **SwiftFormat** (`.swiftformat`): 120 columns, 4-space indent, Swift 6.2 rules. Owns all formatting.
- **SwiftLint** (`.swiftlint.yml`): formatting rules disabled; run with `--strict` in CI.
- Shell scripts must work with macOS's bash 3.2 (no `mapfile`; guard empty arrays under `set -u`).

## Logging & Debugging

### OSLog / Logger (Swift)
Use `Logger` from `import OSLog`. Organize by subsystem (bundle ID) and category; each module keeps a private logger:

```swift
import OSLog

extension Logger {
    private static let subsystem = Bundle.main.bundleIdentifier!
    static let network  = Logger(subsystem: subsystem, category: "network")
    static let database = Logger(subsystem: subsystem, category: "database")
    static let session  = Logger(subsystem: subsystem, category: "session")
}

Logger.network.info("Status: \(statusCode, privacy: .public)")           // always visible
Logger.session.debug("User: \(userID, privacy: .private(mask: .hash))") // hashed in Console
Logger.database.error("Migration failed: \(error, privacy: .public)")
```

All dynamic values are redacted (`<private>`) outside a debugger unless marked `.public`. Use `.debug`/`.info` freely — they are no-ops in release. Use `.error`/`.fault` for real problems.

Detect test environment at runtime:
```swift
extension ProcessInfo {
    static var isRunningTests: Bool {
        environment["XCTestConfigurationFilePath"] != nil
    }
}
```

### Simulator Log Streaming (CLI)
```bash
# Stream live logs from the booted simulator, filtered to this app
xcrun simctl spawn booted log stream \
  --level debug --style compact \
  --predicate 'subsystem BEGINSWITH "io.github.kaeawc.Spectra"'

# Historical logs from the last hour
xcrun simctl spawn booted log show \
  --last 1h --style compact \
  --predicate 'subsystem BEGINSWITH "io.github.kaeawc.Spectra"'

# Collect a .logarchive as an artifact
xcrun simctl spawn booted log collect \
  --output build/simulator.logarchive --last 30m
```

### Useful simctl Commands
```bash
xcrun simctl launch booted io.github.kaeawc.Spectra      # launch app
xcrun simctl launch --console booted io.github.kaeawc.Spectra  # with stdout
xcrun simctl get_app_container booted io.github.kaeawc.Spectra data  # data dir
xcrun simctl privacy booted grant location io.github.kaeawc.Spectra  # permissions
xcrun simctl delete unavailable                                  # free disk space
```

### Test Result Bundles (Xcode 16+ API)
```bash
# Pass/fail summary
xcrun xcresulttool get test-results summary --path build/iOS.xcresult

# All tests with status
xcrun xcresulttool get test-results tests --path build/iOS.xcresult

# Extract failing test identifiers
xcrun xcresulttool get test-results tests \
  --path build/iOS.xcresult --format json \
  | jq '[.. | objects | select(.testStatus? == "Failure") | .nodeIdentifier]'
```

Crash logs for simulator runs land in `~/Library/Logs/DiagnosticReports/Spectra*.crash`.
