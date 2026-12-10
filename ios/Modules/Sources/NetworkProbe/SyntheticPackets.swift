import Foundation
import Network

/// Raw IP packets that replay an observed connection into the mobile-core engine.
///
/// The engine takes only raw IP packets (`Engine.ingestPacket`); an app without a packet tunnel
/// never sees its own packets. So the shell rebuilds the two facts the engine names a flow from:
/// a DNS answer mapping the hostname to the remote address, then the connection's opening packets
/// (a TCP SYN and SYN-ACK, or one UDP datagram each way for QUIC). The addresses and ports are
/// the real ones from `URLSessionTaskMetrics`; the resolver address is a documentation address,
/// and no payload is sent.
public enum SyntheticPackets {
    /// The resolver the replayed DNS answers come from (TEST-NET-1 / the IPv6 documentation prefix).
    public static let resolverIPv4 = "192.0.2.53"
    public static let resolverIPv6 = "2001:db8::53"
    /// The local endpoint when the metrics did not report one, or reported another family.
    public static let fallbackLocalIPv4 = "192.0.2.10"
    public static let fallbackLocalIPv6 = "2001:db8::10"
    public static let fallbackLocalPort: UInt16 = 49152

    public struct Packet: Sendable, Equatable {
        public var bytes: Data
        /// Microseconds after the replay's start.
        public var offsetMicros: UInt64
    }

    /// The packets that replay `connection`, or `nil` when its remote address does not parse or
    /// its hostname cannot be encoded in DNS.
    public static func replay(_ connection: ObservedConnection) -> [Packet]? {
        guard let remote = IPAddress(connection.remoteAddress),
              let name = dnsName(connection.host)
        else { return nil }
        let local = connection.localAddress.flatMap(IPAddress.init).flatMap { $0.isV4 == remote.isV4 ? $0 : nil }
            ?? IPAddress(remote.isV4 ? fallbackLocalIPv4 : fallbackLocalIPv6)!
        let resolver = IPAddress(remote.isV4 ? resolverIPv4 : resolverIPv6)!
        let localPort = connection.localPort ?? fallbackLocalPort
        let remotePort = connection.remotePort

        let answer = dnsAnswer(id: 0x5350, name: name, address: remote)
        let dns = ip(resolver, local, proto: udp, udpSegment(53, 5353, answer))
        let opening: [Data] = if connection.isQUIC {
            [
                ip(local, remote, proto: udp, udpSegment(localPort, remotePort)),
                ip(remote, local, proto: udp, udpSegment(remotePort, localPort)),
            ]
        } else {
            [
                ip(local, remote, proto: tcp, tcpSegment(localPort, remotePort, flags: syn)),
                ip(remote, local, proto: tcp, tcpSegment(remotePort, localPort, flags: syn | ack)),
            ]
        }
        return ([dns] + opening).enumerated().map { index, bytes in
            Packet(bytes: bytes, offsetMicros: UInt64(index) * 1000)
        }
    }

    // MARK: Encoding

    static let tcp: UInt8 = 6
    static let udp: UInt8 = 17
    static let syn: UInt8 = 0x02
    static let ack: UInt8 = 0x10

    /// The labels of `host` as DNS wire format, or `nil` when a label is empty or too long.
    static func dnsName(_ host: String) -> Data? {
        let trimmed = host.hasSuffix(".") ? String(host.dropLast()) : host
        var out = Data()
        for label in trimmed.split(separator: ".", omittingEmptySubsequences: false) {
            let bytes = Data(label.utf8)
            guard (1 ... 63).contains(bytes.count) else { return nil }
            out.append(UInt8(bytes.count))
            out.append(bytes)
        }
        out.append(0)
        return out.count <= 255 ? out : nil
    }

    /// A DNS response with one question and one A (IPv4) or AAAA (IPv6) answer.
    static func dnsAnswer(id: UInt16, name: Data, address: IPAddress) -> Data {
        let type: UInt16 = address.isV4 ? 1 : 28
        var message = Data()
        message.append(be: id)
        message.append(contentsOf: [0x81, 0x80, 0, 1, 0, 1, 0, 0, 0, 0])
        message.append(name)
        message.append(be: type)
        message.append(be: UInt16(1))
        // The answer names the question by pointer (offset 12), class IN, TTL 300.
        message.append(contentsOf: [0xC0, 12])
        message.append(be: type)
        message.append(be: UInt16(1))
        message.append(be: UInt32(300))
        message.append(be: UInt16(address.bytes.count))
        message.append(address.bytes)
        return message
    }

    static func udpSegment(_ source: UInt16, _ destination: UInt16, _ payload: Data = Data()) -> Data {
        var datagram = Data()
        datagram.append(be: source)
        datagram.append(be: destination)
        datagram.append(be: UInt16(8 + payload.count))
        datagram.append(be: UInt16(0))
        datagram.append(payload)
        return datagram
    }

    static func tcpSegment(_ source: UInt16, _ destination: UInt16, flags: UInt8) -> Data {
        var segment = Data()
        segment.append(be: source)
        segment.append(be: destination)
        segment.append(be: UInt32(1)) // sequence
        segment.append(be: UInt32(flags & ack != 0 ? 2 : 0)) // acknowledgement
        segment.append(contentsOf: [0x50, flags, 0xFA, 0xF0, 0, 0, 0, 0]) // 20-byte header, window, no checksum
        return segment
    }

    /// An IPv4 or IPv6 packet around `payload`. Transport checksums are left zero: the engine's
    /// flow parser does not verify them.
    static func ip(_ source: IPAddress, _ destination: IPAddress, proto: UInt8, _ payload: Data) -> Data {
        var packet = Data()
        if source.isV4 {
            packet.append(contentsOf: [0x45, 0])
            packet.append(be: UInt16(20 + payload.count))
            packet.append(contentsOf: [0, 0, 0x40, 0, 64, proto, 0, 0])
            packet.append(source.bytes)
            packet.append(destination.bytes)
            let checksum = ipv4Checksum(packet)
            packet[10] = UInt8(checksum >> 8)
            packet[11] = UInt8(checksum & 0xFF)
        } else {
            packet.append(contentsOf: [0x60, 0, 0, 0])
            packet.append(be: UInt16(payload.count))
            packet.append(contentsOf: [proto, 64])
            packet.append(source.bytes)
            packet.append(destination.bytes)
        }
        packet.append(payload)
        return packet
    }

    static func ipv4Checksum(_ header: Data) -> UInt16 {
        let bytes = [UInt8](header)
        var sum: UInt32 = 0
        for i in stride(from: 0, to: bytes.count, by: 2) {
            sum += UInt32(bytes[i]) << 8 | UInt32(i + 1 < bytes.count ? bytes[i + 1] : 0)
        }
        while sum >> 16 != 0 {
            sum = (sum & 0xFFFF) + (sum >> 16)
        }
        return ~UInt16(sum)
    }
}

/// An IPv4 or IPv6 address in network byte order.
struct IPAddress: Equatable {
    var bytes: Data

    var isV4: Bool {
        bytes.count == 4
    }

    init?(_ text: String) {
        if let ipv4 = IPv4Address(text) {
            bytes = ipv4.rawValue
        } else if let ipv6 = IPv6Address(text) {
            bytes = ipv6.rawValue
        } else {
            return nil
        }
    }
}

extension Data {
    fileprivate mutating func append(be value: some FixedWidthInteger) {
        Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0) }
    }
}
