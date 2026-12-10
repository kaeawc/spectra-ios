import NetworkProbe
import SwiftUI

/// The one screen: what the core is, what the engine reports, and a button that makes real
/// requests and replays their connections into the engine.
///
/// Accessibility identifiers are stable so UI tests and the simulator driver can find each value.
public struct AppView: View {
    let model: AppModel

    public init(model: AppModel) {
        self.model = model
    }

    public var body: some View {
        NavigationStack {
            List {
                CoreSection(info: model.engine.info, capabilities: model.report?.capabilities)
                ReportSection(model: model)
                ExerciseSection(model: model)
                if let report = model.report {
                    FindingsSection(findings: report.findings, intel: report.intel)
                    FlowsSection(flows: report.flows)
                }
            }
            .navigationTitle("Spectra")
            .refreshable { model.refresh() }
        }
    }
}

private struct CoreSection: View {
    let info: EngineInfo
    let capabilities: CoreCapabilities?

    var body: some View {
        Section("Mobile core") {
            Row("Version", info.coreVersion, id: "core.version")
            Row("Source", info.source, id: "core.source")
            Row("Engine", info.error.map { "Failed: \($0)" } ?? "Running", id: "core.status")
            if let capabilities {
                Row("Tier", capabilities.tier, id: "core.tier")
                Row("Trackers", yesNo(capabilities.trackers), id: "core.trackers")
                Row("Persistence", yesNo(capabilities.persistence), id: "core.persistence")
                Row("Packet capture", yesNo(capabilities.packetCapture), id: "core.packetCapture")
            }
            if let path = info.storePath {
                Row("Store", (path as NSString).lastPathComponent, id: "core.storePath")
            }
        }
    }

    private func yesNo(_ value: Bool) -> String {
        value ? "Yes" : "No"
    }
}

private struct ReportSection: View {
    let model: AppModel

    var body: some View {
        Section("Engine report") {
            if let report = model.report {
                ForEach(report.stats) { stat in
                    Row(stat.label, "\(stat.value)", id: "stats.\(stat.id)")
                }
                Row("Live flows", "\(report.flows.count)", id: "engine.flows.count")
                Row("Findings", "\(report.findings.count)", id: "engine.findings.count")
            } else {
                Text("No report: the engine did not start.")
                    .accessibilityIdentifier("engine.report.unavailable")
            }
            Button("Refresh Report", systemImage: "arrow.clockwise") { model.refresh() }
                .accessibilityIdentifier("engine.refresh")
        }
    }
}

private struct ExerciseSection: View {
    let model: AppModel

    var body: some View {
        Section {
            Button {
                Task { await model.exerciseNetwork() }
            } label: {
                Label("Exercise Network", systemImage: "network")
            }
            .disabled(model.exerciseState == .running)
            .accessibilityIdentifier("exercise.button")

            Row("State", stateText, id: "exercise.state")
            ForEach(model.probeResults) { result in
                ProbeRow(result: result)
            }
            if model.exerciseState == .finished {
                Row(
                    "Replayed",
                    "\(model.replay.connections) connections, \(model.replay.decoded)/\(model.replay.packets) packets",
                    id: "exercise.replayed",
                )
                if let outcome = model.persistOutcome {
                    Row("Persisted", persistText(outcome), id: "exercise.persisted")
                }
            }
        } header: {
            Text("Exercise network")
        } footer: {
            Text(
                """
                Makes real HTTPS requests, then replays each connection into the engine as packets \
                rebuilt from URLSession metrics: a DNS answer and the opening TCP (or QUIC) packets.
                """,
            )
        }
    }

    private var stateText: String {
        switch model.exerciseState {
        case .idle: "Idle"
        case .running: "Running"
        case .finished: "Finished"
        }
    }

    private func persistText(_ outcome: PersistOutcome) -> String {
        switch outcome {
        case let .saved(ids): "Saved, \(ids.count) issues"
        case let .failed(reason): "Failed: \(reason)"
        }
    }
}

private struct ProbeRow: View {
    let result: ProbeResult

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(result.host)
                Spacer()
                Text(outcomeText).foregroundStyle(isSuccess ? .green : .red)
            }
            if let connection = result.connection {
                Text(
                    "\(connection.remoteAddress):\(connection.remotePort) \(connection.networkProtocol ?? "")"
                        + " \(result.milliseconds) ms",
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("exercise.result.\(result.host)")
    }

    private var isSuccess: Bool {
        if case .response = result.outcome { true } else { false }
    }

    private var outcomeText: String {
        switch result.outcome {
        case let .response(status): "HTTP \(status)"
        case let .failure(reason): reason
        }
    }
}

private struct FindingsSection: View {
    let findings: [FindingSummary]
    let intel: IntelSummary?

    var body: some View {
        Section {
            if findings.isEmpty {
                Text("No tracker contacts yet.")
            }
            ForEach(Array(findings.enumerated()), id: \.element.id) { index, finding in
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(finding.tracker) (\(finding.severity))").font(.headline)
                    Text(finding.hosts.joined(separator: ", ")).font(.caption)
                    Text(finding.message).font(.caption).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("engine.finding.\(index)")
            }
        } header: {
            Text("Tracker findings")
        } footer: {
            if let intel {
                Text("\(intel.attribution) Dataset \(intel.datasetVersion).")
                    .accessibilityIdentifier("core.intel")
            }
        }
    }
}

private struct FlowsSection: View {
    let flows: [FlowSummary]

    var body: some View {
        Section("Live flows") {
            ForEach(Array(flows.enumerated()), id: \.element.id) { index, flow in
                VStack(alignment: .leading, spacing: 2) {
                    Text(flow.displayName ?? flow.remote)
                    Text(detail(flow)).font(.caption).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("engine.flow.\(index)")
            }
        }
    }

    private func detail(_ flow: FlowSummary) -> String {
        var parts = [flow.transport, flow.remote, "name: \(flow.nameSource)"]
        if !flow.trackers.isEmpty {
            parts.append("trackers: \(flow.trackers.joined(separator: ", "))")
        }
        return parts.joined(separator: " · ")
    }
}

/// A label and value whose value carries `id`.
private struct Row: View {
    let label: String
    let value: String
    let id: String

    init(_ label: String, _ value: String, id: String) {
        self.label = label
        self.value = value
        self.id = id
    }

    var body: some View {
        LabeledContent(label) {
            Text(value)
                .multilineTextAlignment(.trailing)
                .accessibilityIdentifier(id)
        }
    }
}

#Preview {
    AppView(model: AppModel(engine: .preview, probe: .fixed([])))
}

extension EngineClient {
    /// A fixed report for previews.
    static let preview = EngineClient(
        info: EngineInfo(coreVersion: "mobile-core-v0.3.0-dev.1", source: "preview", storePath: "spectra.sqlite"),
        report: { _ in
            EngineReport(
                capabilities: CoreCapabilities(tier: "store", trackers: true, persistence: true, packetCapture: false),
                stats: [Stat(id: "packets", label: "Packets", value: 0)],
                flows: [],
                findings: [],
                intel: nil,
            )
        },
        ingest: { _, _ in true },
        persist: { _ in .saved(issueIDs: []) },
    )
}
