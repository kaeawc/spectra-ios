#!/usr/bin/env bash
#
# Downloads the Swift bindings (SpectraMobileCore.swift) of the mobile-core release that
# ios/MobileCore/Package.swift pins, checks them against the release's SHA256SUMS, and puts them in
# ios/MobileCore/Sources/SpectraCore/Generated/ (untracked). SwiftPM fetches the XCFramework itself
# from the binary target's URL and checksum. Needs gh (authenticated) and shasum.
#
# Usage: bash scripts/mobile-core/fetch.sh
#
# With SPECTRA_MOBILE_CORE=local (see scripts/mobile-core/use-local.sh), the local bindings are kept.

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

if [[ "${SPECTRA_MOBILE_CORE:-}" == "local" ]]; then
  echo "SPECTRA_MOBILE_CORE=local: keeping the local bindings from scripts/mobile-core/use-local.sh."
  exit 0
fi

tag="$(pinned_tag)"
if [[ -z "$tag" ]]; then
  echo "No releaseTag in $MOBILE_CORE_MANIFEST" >&2
  exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

echo "Fetching SpectraMobileCore.swift from $SPECTRA_REPO $tag"
gh release download "$tag" --repo "$SPECTRA_REPO" --dir "$work" \
  --pattern SpectraMobileCore.swift --pattern SHA256SUMS
(cd "$work" && grep -E ' \*?SpectraMobileCore\.swift$' SHA256SUMS | shasum -a 256 -c -)

mkdir -p "$GENERATED_DIR"
mv "$work/SpectraMobileCore.swift" "$GENERATED_SWIFT"
echo "Wrote $GENERATED_SWIFT"
