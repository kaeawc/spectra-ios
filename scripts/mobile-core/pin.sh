#!/usr/bin/env bash
#
# Pins a mobile-core prerelease: writes its tag and the checksum of SpectraMobileCore.xcframework.zip
# (from the release's .checksum asset) into ios/MobileCore/Package.swift, and the tag into
# MobileCoreBuild.swift, then fetches the matching Swift bindings. Needs gh (authenticated).
#
# Usage: bash scripts/mobile-core/pin.sh [tag]
#   tag  a kaeawc/spectra release such as mobile-core-v0.3.0-dev.1 (default: the pinned one, to
#        re-check its checksum)

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

tag="${1:-$(pinned_tag)}"
if [[ ! "$tag" =~ ^mobile-core-v[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9.]+)?$ ]]; then
  echo "Not a mobile-core tag: '$tag'" >&2
  exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

echo "Fetching the XCFramework checksum from $SPECTRA_REPO $tag"
gh release download "$tag" --repo "$SPECTRA_REPO" --dir "$work" \
  --pattern SpectraMobileCore.xcframework.zip.checksum
checksum="$(tr -d '[:space:]' <"$work/SpectraMobileCore.xcframework.zip.checksum")"
if [[ ! "$checksum" =~ ^[0-9a-f]{64}$ ]]; then
  echo "The release's checksum asset is not a SwiftPM checksum: '$checksum'" >&2
  exit 1
fi

perl -pi -e "s/^let releaseTag = \".*\"\$/let releaseTag = \"$tag\"/" "$MOBILE_CORE_MANIFEST"
perl -pi -e "s/^let releaseChecksum = \".*\"\$/let releaseChecksum = \"$checksum\"/" "$MOBILE_CORE_MANIFEST"
perl -pi -e "s/^(\s*public static let releaseTag = )\".*\"\$/\$1\"$tag\"/" "$MOBILE_CORE_BUILD_SWIFT"

echo "Pinned $tag ($checksum)"
bash "$(dirname "${BASH_SOURCE[0]}")/fetch.sh"
