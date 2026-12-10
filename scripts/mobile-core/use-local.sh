#!/usr/bin/env bash
#
# Prepares a local spectra build in place of the pinned release: copies SpectraMobileCore.xcframework
# into ios/MobileCore/LocalBinaries/ (SwiftPM reads a local binary target only from inside the
# package) and its generated SpectraMobileCore.swift into Sources/SpectraCore/Generated/ (both
# untracked). Builds then use it with SPECTRA_MOBILE_CORE=local in their environment:
#
#   export SPECTRA_MOBILE_CORE=local
#   bash scripts/ios/xcodegen-generate.sh && bash scripts/ios/build.sh
#
# The app shows "local" as the core's source.
#
# Usage: bash scripts/mobile-core/use-local.sh [spectra-checkout | bindings-dir]
#        bash scripts/mobile-core/use-local.sh --off
#
#   spectra-checkout  a kaeawc/spectra checkout after `make mobile-bindings-ios`; its
#                     target/mobile/ios is used (default: $SPECTRA_DIR, else ../spectra)
#   bindings-dir      a directory holding SpectraMobileCore.xcframework and swift/
#   --off             removes the local copy; unset SPECTRA_MOBILE_CORE and run
#                     scripts/mobile-core/fetch.sh for the release bindings

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

if [[ "${1:-}" == "--off" ]]; then
  rm -rf "$MOBILE_CORE_DIR/LocalBinaries" "$GENERATED_SWIFT"
  echo "Removed the local mobile-core. Next: unset SPECTRA_MOBILE_CORE; bash scripts/mobile-core/fetch.sh"
  exit 0
fi

source_dir="${1:-${SPECTRA_DIR:-$PROJECT_ROOT/../spectra}}"
if [[ -d "$source_dir/target/mobile/ios" ]]; then
  source_dir="$source_dir/target/mobile/ios"
fi
framework="$source_dir/SpectraMobileCore.xcframework"
bindings="$source_dir/swift/SpectraMobileCore.swift"

if [[ ! -f "$framework/Info.plist" || ! -f "$bindings" ]]; then
  echo "No SpectraMobileCore.xcframework and swift/SpectraMobileCore.swift in $source_dir" >&2
  echo "Build them in the spectra checkout with: make mobile-bindings-ios" >&2
  exit 1
fi

rm -rf "$LOCAL_FRAMEWORK"
mkdir -p "$(dirname "$LOCAL_FRAMEWORK")" "$GENERATED_DIR"
ditto "$framework" "$LOCAL_FRAMEWORK"
cp "$bindings" "$GENERATED_SWIFT"
echo "Copied the local mobile-core from $source_dir"
echo "Build with it: export SPECTRA_MOBILE_CORE=local"
