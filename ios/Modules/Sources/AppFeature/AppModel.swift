import Foundation
import NetworkProbe
import Observation

/// State and behavior behind ``AppView``: the engine's report and the network exercise.
@Observable
public final class AppModel {
    public enum ExerciseState: Equatable {
        case idle
        case running
        case finished
    }

    /// How many replayed packets the engine decoded, of how many were fed.
    public struct Replay: Equatable {
        public var connections = 0
        public var packets = 0
        public var decoded = 0
    }

    public let engine: EngineClient
    public let probe: NetworkProbe
    public let targets: [URL]

    public private(set) var report: EngineReport?
    public private(set) var exerciseState = ExerciseState.idle
    public private(set) var probeResults: [ProbeResult] = []
    public private(set) var replay = Replay()
    public private(set) var persistOutcome: PersistOutcome?

    @ObservationIgnored private let now: @Sendable () -> Date

    public init(
        engine: EngineClient,
        probe: NetworkProbe,
        targets: [URL] = NetworkProbe.defaultTargets,
        now: @escaping @Sendable () -> Date = Date.init,
    ) {
        self.engine = engine
        self.probe = probe
        self.targets = targets
        self.now = now
        refresh()
    }

    /// Reads the engine's report again.
    public func refresh() {
        report = engine.report(nowMicros())
    }

    /// Requests every target, replays each observed connection into the engine, then refreshes
    /// the report and persists it.
    public func exerciseNetwork() async {
        guard exerciseState != .running else { return }
        exerciseState = .running
        probeResults = await probe.run(targets)
        replay = feed(probeResults)
        refresh()
        persistOutcome = await engine.persist(nowMicros())
        exerciseState = .finished
    }

    /// Feeds the replay packets of every observed connection, each connection at its own start.
    func feed(_ results: [ProbeResult]) -> Replay {
        var replay = Replay()
        let start = nowMicros()
        for (index, connection) in results.compactMap(\.connection).enumerated() {
            guard let packets = SyntheticPackets.replay(connection) else { continue }
            replay.connections += 1
            for packet in packets {
                replay.packets += 1
                let timestamp = start + UInt64(index) * 10000 + packet.offsetMicros
                if engine.ingest(packet.bytes, timestamp) {
                    replay.decoded += 1
                }
            }
        }
        return replay
    }

    func nowMicros() -> UInt64 {
        UInt64(max(0, now().timeIntervalSince1970 * 1_000_000))
    }
}
