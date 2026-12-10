import Foundation

/// The mobile-core engine as the UI sees it: a struct of closures over the real `Engine`
/// (built in the app target, which links the binary), so this module and its tests never link
/// the iOS-only XCFramework.
public nonisolated struct EngineClient: Sendable {
    public var info: EngineInfo
    /// `Engine.report(nowMicros:)`; `nil` when the engine could not be created.
    public var report: @Sendable (_ nowMicros: UInt64) -> EngineReport?
    /// `Engine.ingestPacket(packet:timestampMicros:appUid:)` without an app uid; whether it decoded.
    public var ingest: @Sendable (_ packet: Data, _ timestampMicros: UInt64) -> Bool
    /// `Engine.persist(nowMicros:)`, off the main thread (it writes SQLite synchronously).
    public var persist: @Sendable (_ nowMicros: UInt64) async -> PersistOutcome

    public init(
        info: EngineInfo,
        report: @escaping @Sendable (_ nowMicros: UInt64) -> EngineReport?,
        ingest: @escaping @Sendable (_ packet: Data, _ timestampMicros: UInt64) -> Bool,
        persist: @escaping @Sendable (_ nowMicros: UInt64) async -> PersistOutcome,
    ) {
        self.info = info
        self.report = report
        self.ingest = ingest
        self.persist = persist
    }

    /// An engine that failed to start: every call is a no-op and `info.error` says why.
    public static func unavailable(_ info: EngineInfo) -> EngineClient {
        EngineClient(
            info: info,
            report: { _ in nil },
            ingest: { _, _ in false },
            persist: { _ in .failed(info.error ?? "engine unavailable") },
        )
    }
}

/// What the shell knows about the core it linked.
public nonisolated struct EngineInfo: Sendable, Equatable {
    /// The pinned mobile-core release tag the package declares.
    public var coreVersion: String
    /// `release` (the pinned binary target) or `local` (a local spectra build).
    public var source: String
    /// The SQLite store path, in Application Support.
    public var storePath: String?
    /// Why the engine did not start; `nil` when it did.
    public var error: String?

    public init(coreVersion: String, source: String, storePath: String?, error: String? = nil) {
        self.coreVersion = coreVersion
        self.source = source
        self.storePath = storePath
        self.error = error
    }
}

public nonisolated enum PersistOutcome: Sendable, Equatable {
    /// The issue ids the persist touched.
    case saved(issueIDs: [String])
    case failed(String)
}
