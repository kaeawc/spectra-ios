@testable import AppFeature
import Foundation
import NetworkProbe
import Synchronization
import Testing

struct AppModelTests {
    /// An engine that records what it is fed and reports how many packets it saw.
    nonisolated final class FakeEngine: Sendable {
        let fed = Mutex<[(Data, UInt64)]>([])
        let persisted = Mutex<[UInt64]>([])

        var client: EngineClient {
            EngineClient(
                info: EngineInfo(coreVersion: "mobile-core-v0.0.0-test", source: "test", storePath: nil),
                report: { _ in
                    EngineReport(
                        capabilities: CoreCapabilities(
                            tier: "store",
                            trackers: true,
                            persistence: true,
                            packetCapture: false,
                        ),
                        stats: [Stat(id: "packets", label: "Packets", value: UInt64(self.fed.withLock(\.count)))],
                        flows: [],
                        findings: [],
                        intel: nil,
                    )
                },
                ingest: { packet, timestamp in
                    self.fed.withLock { $0.append((packet, timestamp)) }
                    return true
                },
                persist: { now in
                    self.persisted.withLock { $0.append(now) }
                    return .saved(issueIDs: ["issue-1"])
                },
            )
        }
    }

    nonisolated static let start = Date(timeIntervalSince1970: 1_700_000_000)

    @Test
    func `the model reads the report on creation`() {
        let engine = FakeEngine()
        let model = AppModel(engine: engine.client, probe: .fixed([]), now: { Self.start })
        #expect(model.report?.capabilities.tier == "store")
        #expect(model.report?.stat("packets") == 0)
    }

    @Test
    func `exercising replays each observed connection, then persists`() async {
        let engine = FakeEngine()
        let failed = ProbeResult(
            url: URL(string: "https://down.example/")!,
            outcome: .failure("offline"),
            milliseconds: 1,
            connection: nil,
        )
        let probe = NetworkProbe.fixed(AppEnvironment.uiTestResults + [failed])
        let model = AppModel(engine: engine.client, probe: probe, now: { Self.start })

        await model.exerciseNetwork()

        #expect(model.exerciseState == .finished)
        #expect(model.probeResults.count == 3)
        #expect(model.replay == AppModel.Replay(connections: 2, packets: 6, decoded: 6))
        #expect(model.report?.stat("packets") == 6)
        #expect(model.persistOutcome == .saved(issueIDs: ["issue-1"]))

        let micros: UInt64 = 1_700_000_000_000_000
        let timestamps = engine.fed.withLock { $0.map(\.1) }
        #expect(timestamps == [micros, micros + 1000, micros + 2000, micros + 10000, micros + 11000, micros + 12000])
        #expect(engine.persisted.withLock(\.self) == [micros])
    }

    @Test
    func `an engine that failed to start reports nothing and refuses to persist`() async {
        let info = EngineInfo(coreVersion: "v", source: "release", storePath: nil, error: "no store")
        let model = AppModel(engine: .unavailable(info), probe: .fixed(AppEnvironment.uiTestResults))
        #expect(model.report == nil)

        await model.exerciseNetwork()
        #expect(model.replay.decoded == 0)
        #expect(model.replay.packets == 6)
        #expect(model.persistOutcome == .failed("no store"))
    }
}
