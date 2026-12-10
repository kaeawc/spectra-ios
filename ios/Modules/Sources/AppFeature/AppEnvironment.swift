import Foundation
import NetworkProbe

/// Launch-time choices the app target makes before building ``AppModel``.
public enum AppEnvironment {
    /// Launch argument UI tests pass: the probe answers fixed results instead of using the
    /// network, so the engine sees the same replay every run. The engine itself stays real.
    public static let uiTestingArgument = "--ui-testing"

    /// The probe for a launch with `arguments`.
    public static func probe(arguments: [String] = ProcessInfo.processInfo.arguments) -> NetworkProbe {
        arguments.contains(uiTestingArgument) ? .fixed(uiTestResults) : .live
    }

    /// One ordinary host and one tracker host, at documentation-range addresses.
    static let uiTestResults = [
        ProbeResult(
            url: URL(string: "https://example.com/")!,
            outcome: .response(statusCode: 200),
            milliseconds: 12,
            connection: ObservedConnection(
                host: "example.com",
                remoteAddress: "203.0.113.1",
                remotePort: 443,
                localAddress: "192.0.2.10",
                localPort: 50001,
                networkProtocol: "h2",
            ),
        ),
        ProbeResult(
            url: URL(string: "https://graph.facebook.com/")!,
            outcome: .response(statusCode: 400),
            milliseconds: 15,
            connection: ObservedConnection(
                host: "graph.facebook.com",
                remoteAddress: "203.0.113.2",
                remotePort: 443,
                localAddress: "192.0.2.10",
                localPort: 50002,
                networkProtocol: "h2",
            ),
        ),
    ]
}
