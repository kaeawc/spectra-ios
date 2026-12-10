/// Which mobile-core this build linked. The generated bindings carry no version of their own, so
/// the shell reports the release tag it pins.
public enum MobileCoreBuild {
    /// The pinned kaeawc/spectra prerelease; scripts/mobile-core/pin.sh keeps it equal to
    /// `releaseTag` in ../../Package.swift.
    public static let releaseTag = "mobile-core-v0.3.0-dev.1"

    /// `local` when the package used LocalBinaries/ (scripts/mobile-core/use-local.sh), else `release`.
    public static let source: String = {
        #if SPECTRA_MOBILE_CORE_LOCAL
            "local"
        #else
            "release"
        #endif
    }()
}
