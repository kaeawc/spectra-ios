import Foundation

/// `Report` from mobile-core, reduced to what the screen shows.
public nonisolated struct EngineReport: Sendable, Equatable {
    public var capabilities: CoreCapabilities
    public var stats: [Stat]
    public var flows: [FlowSummary]
    public var findings: [FindingSummary]
    public var intel: IntelSummary?

    public init(
        capabilities: CoreCapabilities,
        stats: [Stat],
        flows: [FlowSummary],
        findings: [FindingSummary],
        intel: IntelSummary?,
    ) {
        self.capabilities = capabilities
        self.stats = stats
        self.flows = flows
        self.findings = findings
        self.intel = intel
    }

    public func stat(_ id: String) -> UInt64? {
        stats.first { $0.id == id }?.value
    }
}

/// `Capabilities`: what this build of the core compiled in.
public nonisolated struct CoreCapabilities: Sendable, Equatable {
    /// `store`, `direct` or `developer`.
    public var tier: String
    public var trackers: Bool
    public var persistence: Bool
    public var packetCapture: Bool

    public init(tier: String, trackers: Bool, persistence: Bool, packetCapture: Bool) {
        self.tier = tier
        self.trackers = trackers
        self.persistence = persistence
        self.packetCapture = packetCapture
    }
}

/// One `Stats` counter; `id` is the report JSON key (`packets`, `flows_active`, ...).
public nonisolated struct Stat: Sendable, Equatable, Identifiable {
    public var id: String
    public var label: String
    public var value: UInt64

    public init(id: String, label: String, value: UInt64) {
        self.id = id
        self.label = label
        self.value = value
    }
}

/// One live `FlowRecord`.
public nonisolated struct FlowSummary: Sendable, Equatable, Identifiable {
    /// `tcp`, `udp` or the protocol number.
    public var transport: String
    public var remote: String
    public var displayName: String?
    /// `unknown`, `dns`, `sni` or `echIpOnly`.
    public var nameSource: String
    public var trackers: [String]

    public init(transport: String, remote: String, displayName: String?, nameSource: String, trackers: [String]) {
        self.transport = transport
        self.remote = remote
        self.displayName = displayName
        self.nameSource = nameSource
        self.trackers = trackers
    }

    public var id: String {
        "\(transport) \(remote)"
    }
}

/// One `Finding`: a tracker contact.
public nonisolated struct FindingSummary: Sendable, Equatable, Identifiable {
    public var ruleID: String
    /// `info` or `warning`.
    public var severity: String
    public var tracker: String
    public var categories: [String]
    public var hosts: [String]
    public var message: String

    public init(
        ruleID: String,
        severity: String,
        tracker: String,
        categories: [String],
        hosts: [String],
        message: String,
    ) {
        self.ruleID = ruleID
        self.severity = severity
        self.tracker = tracker
        self.categories = categories
        self.hosts = hosts
        self.message = message
    }

    public var id: String {
        "\(ruleID) \(tracker)"
    }
}

/// `IntelInfo`: the tracker dataset and the attribution to show with tracker results.
public nonisolated struct IntelSummary: Sendable, Equatable {
    public var datasetVersion: String
    public var attribution: String
    public var loadError: String?

    public init(datasetVersion: String, attribution: String, loadError: String?) {
        self.datasetVersion = datasetVersion
        self.attribution = attribution
        self.loadError = loadError
    }
}
