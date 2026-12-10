import Foundation

/// The connection a request went over, as `URLSessionTaskMetrics` reported it.
public struct ObservedConnection: Sendable, Equatable {
    /// The hostname the request named.
    public var host: String
    public var remoteAddress: String
    public var remotePort: UInt16
    public var localAddress: String?
    public var localPort: UInt16?
    /// ALPN protocol: `h2`, `http/1.1`, `h3` (QUIC), ...
    public var networkProtocol: String?
    public var reusedConnection: Bool

    public init(
        host: String,
        remoteAddress: String,
        remotePort: UInt16,
        localAddress: String? = nil,
        localPort: UInt16? = nil,
        networkProtocol: String? = nil,
        reusedConnection: Bool = false,
    ) {
        self.host = host
        self.remoteAddress = remoteAddress
        self.remotePort = remotePort
        self.localAddress = localAddress
        self.localPort = localPort
        self.networkProtocol = networkProtocol
        self.reusedConnection = reusedConnection
    }

    /// Whether the request went over QUIC (UDP) rather than TCP.
    public var isQUIC: Bool {
        networkProtocol == "h3"
    }
}

/// One request the probe made.
public struct ProbeResult: Sendable, Equatable, Identifiable {
    public enum Outcome: Sendable, Equatable {
        case response(statusCode: Int)
        case failure(String)
    }

    public var url: URL
    public var outcome: Outcome
    public var milliseconds: Int
    /// `nil` when the request failed before connecting or the metrics named no remote address.
    public var connection: ObservedConnection?

    public init(url: URL, outcome: Outcome, milliseconds: Int, connection: ObservedConnection?) {
        self.url = url
        self.outcome = outcome
        self.milliseconds = milliseconds
        self.connection = connection
    }

    public var id: URL {
        url
    }

    public var host: String {
        url.host() ?? url.absoluteString
    }
}
