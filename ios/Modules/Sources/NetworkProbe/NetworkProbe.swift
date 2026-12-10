import Foundation
import Synchronization

/// Makes real HTTPS requests and reports the connection each one used.
///
/// A struct of closures, so tests and UI tests swap in a fixed answer instead of the network.
public struct NetworkProbe: Sendable {
    /// Requests every URL concurrently; results come back in `urls` order.
    public var run: @Sendable (_ urls: [URL]) async -> [ProbeResult]

    public init(run: @escaping @Sendable (_ urls: [URL]) async -> [ProbeResult]) {
        self.run = run
    }

    /// Well-known hosts: two ordinary sites and one tracker host (Facebook's Graph API, in the
    /// Exodus tracker list as `\.facebook\.com`).
    public static let defaultTargets = [
        URL(string: "https://example.com/")!,
        URL(string: "https://github.com/")!,
        URL(string: "https://graph.facebook.com/")!,
    ]

    /// `URLSession` with an ephemeral configuration: no cache, cookies or credentials kept.
    public static let live = NetworkProbe { urls in
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        return await withTaskGroup(of: (Int, ProbeResult).self) { group in
            for (index, url) in urls.enumerated() {
                group.addTask { await (index, fetch(url, session: session)) }
            }
            var results = [ProbeResult?](repeating: nil, count: urls.count)
            for await (index, result) in group {
                results[index] = result
            }
            return results.compactMap(\.self)
        }
    }

    /// A probe that answers `results` without touching the network.
    public static func fixed(_ results: [ProbeResult]) -> NetworkProbe {
        NetworkProbe { _ in results }
    }
}

private func fetch(_ url: URL, session: URLSession) async -> ProbeResult {
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
    request.httpMethod = "GET"
    let collector = MetricsCollector()
    let start = ContinuousClock.now
    let outcome: ProbeResult.Outcome
    do {
        let (_, response) = try await session.data(for: request, delegate: collector)
        outcome = .response(statusCode: (response as? HTTPURLResponse)?.statusCode ?? 0)
    } catch {
        outcome = .failure(error.localizedDescription)
    }
    let elapsed = ContinuousClock.now - start
    let milliseconds = Int(elapsed.components.seconds * 1000 + elapsed.components.attoseconds / 1_000_000_000_000_000)
    return ProbeResult(url: url, outcome: outcome, milliseconds: milliseconds, connection: collector.connection)
}

/// Keeps the connection from the task's metrics, which URLSession delivers before the task
/// completes.
private final class MetricsCollector: NSObject, URLSessionTaskDelegate, Sendable {
    private let observed = Mutex<ObservedConnection?>(nil)

    var connection: ObservedConnection? {
        observed.withLock { $0 }
    }

    func urlSession(_: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        let host = task.originalRequest?.url?.host() ?? ""
        let connection = metrics.transactionMetrics.last { $0.remoteAddress != nil }.flatMap {
            ObservedConnection(metrics: $0, host: host)
        }
        observed.withLock { $0 = connection }
    }
}

extension ObservedConnection {
    init?(metrics: URLSessionTaskTransactionMetrics, host: String) {
        guard let remote = metrics.remoteAddress, let remotePort = metrics.remotePort.flatMap(UInt16.init(exactly:))
        else { return nil }
        self.init(
            host: host,
            remoteAddress: remote,
            remotePort: remotePort,
            localAddress: metrics.localAddress,
            localPort: metrics.localPort.flatMap(UInt16.init(exactly:)),
            networkProtocol: metrics.networkProtocolName,
            reusedConnection: metrics.isReusedConnection,
        )
    }
}
