#!/usr/bin/env bash
#
# Shared paths for the mobile-core scripts. Source it; don't run it.

# Variables set here are used by the scripts that source this file.
# shellcheck disable=SC2034

PROJECT_ROOT="$(git rev-parse --show-toplevel)"
MOBILE_CORE_DIR="$PROJECT_ROOT/ios/MobileCore"
MOBILE_CORE_MANIFEST="$MOBILE_CORE_DIR/Package.swift"
MOBILE_CORE_BUILD_SWIFT="$MOBILE_CORE_DIR/Sources/SpectraCore/MobileCoreBuild.swift"
GENERATED_DIR="$MOBILE_CORE_DIR/Sources/SpectraCore/Generated"
GENERATED_SWIFT="$GENERATED_DIR/SpectraMobileCore.swift"
LOCAL_FRAMEWORK="$MOBILE_CORE_DIR/LocalBinaries/SpectraMobileCore.xcframework"
SPECTRA_REPO="kaeawc/spectra"

# Prints the release tag Package.swift pins.
pinned_tag() {
  sed -n 's/^let releaseTag = "\(.*\)"$/\1/p' "$MOBILE_CORE_MANIFEST"
}
