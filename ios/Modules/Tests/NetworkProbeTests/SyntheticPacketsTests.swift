import Foundation
@testable import NetworkProbe
import Testing

struct SyntheticPacketsTests {
    let connection = ObservedConnection(
        host: "graph.facebook.com",
        remoteAddress: "203.0.113.2",
        remotePort: 443,
        localAddress: "192.0.2.10",
        localPort: 50002,
        networkProtocol: "h2",
    )

    @Test
    func `a TCP connection replays as a DNS answer, a SYN and a SYN-ACK`() throws {
        let packets = try #require(SyntheticPackets.replay(connection))
        #expect(packets.map(\.offsetMicros) == [0, 1000, 2000])

        let dns = [UInt8](packets[0].bytes)
        #expect(dns[0] == 0x45)
        #expect(dns[9] == 17)
        #expect(Array(dns[12 ..< 16]) == [192, 0, 2, 53])
        #expect(Array(dns[16 ..< 20]) == [192, 0, 2, 10])
        #expect(Int(dns[2]) << 8 | Int(dns[3]) == dns.count)
        // The answer's address is the last four bytes.
        #expect(Array(dns.suffix(4)) == [203, 0, 113, 2])

        let syn = [UInt8](packets[1].bytes)
        #expect(syn[9] == 6)
        #expect(Array(syn[16 ..< 20]) == [203, 0, 113, 2])
        #expect(Int(syn[20]) << 8 | Int(syn[21]) == 50002)
        #expect(Int(syn[22]) << 8 | Int(syn[23]) == 443)
        #expect(syn[33] == SyntheticPackets.syn)

        let synAck = [UInt8](packets[2].bytes)
        #expect(Array(synAck[12 ..< 16]) == [203, 0, 113, 2])
        #expect(synAck[33] == SyntheticPackets.syn | SyntheticPackets.ack)
    }

    @Test
    func `IPv4 headers carry a valid checksum`() throws {
        let packets = try #require(SyntheticPackets.replay(connection))
        for packet in packets {
            #expect(SyntheticPackets.ipv4Checksum(packet.bytes.prefix(20)) == 0)
        }
    }

    @Test
    func `QUIC replays as one UDP datagram each way`() throws {
        var quic = connection
        quic.networkProtocol = "h3"
        let packets = try #require(SyntheticPackets.replay(quic))
        #expect(packets.map { $0.bytes[9] } == [17, 17, 17])
        #expect(packets[1].bytes.count == 28)
    }

    @Test
    func `IPv6 replays use AAAA and the IPv6 resolver`() throws {
        let ipv6 = ObservedConnection(host: "example.com", remoteAddress: "2001:db8::1", remotePort: 443)
        let packets = try #require(SyntheticPackets.replay(ipv6))
        let dns = [UInt8](packets[0].bytes)
        #expect(dns[0] >> 4 == 6)
        #expect(dns[6] == 17)
        // Payload length excludes the 40-byte header.
        #expect(Int(dns[4]) << 8 | Int(dns[5]) == dns.count - 40)
        #expect(Array(dns.suffix(16)) == [0x20, 0x01, 0x0D, 0xB8] + [UInt8](repeating: 0, count: 11) + [1])
        // No local address reported: the fallback, on the default port.
        let syn = [UInt8](packets[1].bytes)
        #expect(Int(syn[40]) << 8 | Int(syn[41]) == Int(SyntheticPackets.fallbackLocalPort))
    }

    @Test
    func `a local address of the other family falls back`() throws {
        var mixed = connection
        mixed.localAddress = "fe80::1"
        let syn = try [UInt8](#require(SyntheticPackets.replay(mixed))[1].bytes)
        #expect(Array(syn[12 ..< 16]) == [192, 0, 2, 10])
    }

    @Test(arguments: ["not an address", "203.0.113.256"])
    func `an unparsable remote address replays nothing`(address: String) {
        var bad = connection
        bad.remoteAddress = address
        #expect(SyntheticPackets.replay(bad) == nil)
    }

    @Test
    func `DNS names encode labels and reject empty ones`() {
        #expect(SyntheticPackets.dnsName("a.bc.") == Data([1, 0x61, 2, 0x62, 0x63, 0]))
        #expect(SyntheticPackets.dnsName("a..b") == nil)
        #expect(SyntheticPackets.dnsName(String(repeating: "x", count: 64)) == nil)
    }
}
