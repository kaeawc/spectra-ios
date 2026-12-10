import AppFeature
import Foundation
import SpectraCore

/// Builds the ``EngineClient`` over a real mobile-core `Engine`, with its store in Application
/// Support.
nonisolated enum LiveEngineClient {
    static let installIDKey = "spectra.installID"

    static func make(fileManager: FileManager = .default, defaults: UserDefaults = .standard) -> EngineClient {
        var info = EngineInfo(coreVersion: MobileCoreBuild.releaseTag, source: MobileCoreBuild.source, storePath: nil)
        do {
            let directory = try fileManager.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true,
            ).appending(path: "Spectra", directoryHint: .isDirectory)
            info.storePath = directory.appending(path: "spectra.sqlite").path(percentEncoded: false)
            let config = EngineConfig(storePath: info.storePath, deviceId: installID(defaults), keepSnapshots: 20)
            let engine = try Engine(config: config)
            return client(engine, info: info)
        } catch {
            info.error = error.localizedDescription
            return .unavailable(info)
        }
    }

    private static func client(_ engine: Engine, info: EngineInfo) -> EngineClient {
        EngineClient(
            info: info,
            report: { EngineReport(engine.report(nowMicros: $0), flows: engine.flows()) },
            ingest: { engine.ingestPacket(packet: $0, timestampMicros: $1, appUid: nil) },
            persist: { now in
                await Task.detached(priority: .utility) {
                    do {
                        return try PersistOutcome.saved(issueIDs: engine.persist(nowMicros: now))
                    } catch {
                        return PersistOutcome.failed(error.localizedDescription)
                    }
                }.value
            },
        )
    }

    /// The store's device id: one random id per install.
    private static func installID(_ defaults: UserDefaults) -> String {
        if let id = defaults.string(forKey: installIDKey) {
            return id
        }
        let id = UUID().uuidString
        defaults.set(id, forKey: installIDKey)
        return id
    }
}

// MARK: Generated types to the UI's

extension EngineReport {
    /// `report` plus the live `flows()`, which the report does not carry.
    nonisolated init(_ report: Report, flows: [FlowRecord]) {
        let stats = report.stats
        self.init(
            capabilities: CoreCapabilities(
                tier: "\(report.capabilities.tier)",
                trackers: report.capabilities.trackers,
                persistence: report.capabilities.persistence,
                packetCapture: report.capabilities.packetCapture,
            ),
            stats: [
                Stat(id: "packets", label: "Packets", value: stats.packets),
                Stat(id: "decode_errors", label: "Decode errors", value: stats.decodeErrors),
                Stat(id: "flows_active", label: "Flows active", value: stats.flowsActive),
                Stat(id: "flows_created", label: "Flows created", value: stats.flowsCreated),
                Stat(id: "dns_responses", label: "DNS responses", value: stats.dnsResponses),
                Stat(id: "tls_client_hellos", label: "TLS ClientHellos", value: stats.tlsClientHellos),
                Stat(id: "quic_client_hellos", label: "QUIC ClientHellos", value: stats.quicClientHellos),
            ],
            flows: flows.map(FlowSummary.init),
            findings: report.findings.map(FindingSummary.init),
            intel: report.intel.map {
                IntelSummary(datasetVersion: $0.datasetVersion, attribution: $0.attribution, loadError: $0.loadError)
            },
        )
    }
}

extension FindingSummary {
    nonisolated init(_ finding: Finding) {
        self.init(
            ruleID: finding.ruleId,
            severity: "\(finding.severity)",
            tracker: finding.tracker.name,
            categories: finding.tracker.categories,
            hosts: finding.hosts,
            message: finding.message,
        )
    }
}

extension FlowSummary {
    nonisolated init(_ flow: FlowRecord) {
        let transport = switch flow.protocol {
        case 6: "tcp"
        case 17: "udp"
        default: "proto \(flow.protocol)"
        }
        self.init(
            transport: transport,
            remote: "\(flow.responderAddr):\(flow.responderPort)",
            displayName: flow.displayName,
            nameSource: "\(flow.nameSource)",
            trackers: flow.trackers.map(\.name),
        )
    }
}
