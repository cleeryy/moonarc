//
//  DiscoveryService.swift
//  MoonArc for macOS
//
//  Bonjour discovery for Sunshine / Apollo hosts advertising _nvstream._tcp,
//  plus a tiny Wake-on-LAN magic packet sender.
//

import Foundation
import Network

struct DiscoveredHost: Identifiable, Equatable {
    var id: String { name }
    var name: String            // Bonjour service name
    var address: String?        // resolved IPv4 (or host name fallback)
    var port: Int?              // resolved port (HTTP 47989)
    var resolving: Bool = true
}

final class DiscoveryService: NSObject, ObservableObject, NetServiceBrowserDelegate, NetServiceDelegate {
    @Published private(set) var discovered: [DiscoveredHost] = []
    @Published private(set) var isSearching: Bool = false

    private var browser: NetServiceBrowser?
    private var pending: [String: NetService] = [:]

    func start() {
        stop()
        discovered = []
        let browser = NetServiceBrowser()
        browser.delegate = self
        self.browser = browser
        isSearching = true
        browser.searchForServices(ofType: "_nvstream._tcp.", inDomain: "local.")
    }

    func stop() {
        browser?.stop()
        browser = nil
        pending.values.forEach { $0.stop() }
        pending.removeAll()
        isSearching = false
    }

    private func updateOnMain(_ block: @escaping () -> Void) {
        if Thread.isMainThread { block() } else { DispatchQueue.main.async { block() } }
    }

    // MARK: NetServiceBrowserDelegate

    func netServiceBrowserWillSearch(_ browser: NetServiceBrowser) {
        updateOnMain { self.isSearching = true }
    }

    func netServiceBrowserDidStopSearch(_ browser: NetServiceBrowser) {
        updateOnMain { self.isSearching = false }
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]) {
        updateOnMain { self.isSearching = false }
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        updateOnMain {
            if !self.discovered.contains(where: { $0.name == service.name }) {
                self.discovered.append(DiscoveredHost(name: service.name, address: nil, port: nil, resolving: true))
            }
            self.pending[service.name] = service
            service.delegate = self
            service.resolve(withTimeout: 3)
        }
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didRemove service: NetService, moreComing: Bool) {
        updateOnMain {
            self.discovered.removeAll { $0.name == service.name }
            self.pending.removeValue(forKey: service.name)
        }
    }

    // MARK: NetServiceDelegate

    func netServiceDidResolveAddress(_ sender: NetService) {
        let addresses = sender.addresses ?? []
        var ipv4: String?
        for data in addresses {
            data.withUnsafeBytes { raw in
                guard let base = raw.baseAddress else { return }
                let family = base.assumingMemoryBound(to: sockaddr.self).pointee.sa_family
                if family == sa_family_t(AF_INET) {
                    let sock = base.assumingMemoryBound(to: sockaddr_in.self).pointee
                    var addr = sock.sin_addr
                    var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                    if inet_ntop(AF_INET, &addr, &buffer, socklen_t(INET_ADDRSTRLEN)) != nil {
                        ipv4 = String(cString: buffer)
                    }
                }
            }
            if ipv4 != nil { break }
        }
        let resolvedHost = ipv4 ?? sender.hostName
        let port = sender.port > 0 ? sender.port : nil
        updateOnMain {
            if let idx = self.discovered.firstIndex(where: { $0.name == sender.name }) {
                self.discovered[idx].address = resolvedHost
                self.discovered[idx].port = port
                self.discovered[idx].resolving = false
            }
            self.pending.removeValue(forKey: sender.name)
        }
    }

    func netService(_ sender: NetService, didNotResolve errorDict: [String: NSNumber]) {
        updateOnMain {
            if let idx = self.discovered.firstIndex(where: { $0.name == sender.name }) {
                self.discovered[idx].resolving = false
            }
            self.pending.removeValue(forKey: sender.name)
        }
    }
}

// MARK: - Wake on LAN

enum WakeOnLAN {
    static func parseMAC(_ raw: String) -> [UInt8]? {
        let cleaned = raw.replacingOccurrences(of: ":", with: "").replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
        guard cleaned.count == 12, let value = UInt64(cleaned, radix: 16) else { return nil }
        return (0..<6).map { UInt8((value >> UInt64(8 * (5 - $0))) & 0xFF) }
    }

    static func magicPacket(macBytes: [UInt8]) -> Data {
        var packet = Data(repeating: 0xFF, count: 6)
        for _ in 0..<16 { packet.append(contentsOf: macBytes) }
        return packet
    }

    /// Sends the magic packet to the host and to the limited broadcast address.
    @discardableResult
    static func send(mac: String, address: String, port: UInt16 = 9) -> Bool {
        guard let bytes = parseMAC(mac) else { return false }
        let packet = magicPacket(macBytes: bytes)
        var ok = false
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var enable: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &enable, socklen_t(MemoryLayout<Int32>.size))

        func sendTo(_ ip: String) {
            var addr = sockaddr_in()
            addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            addr.sin_family = sa_family_t(AF_INET)
            addr.sin_port = port.bigEndian
            if inet_pton(AF_INET, ip, &addr.sin_addr) == 1 {
                let sent = packet.withUnsafeBytes { raw -> ssize_t in
                    withUnsafePointer(to: &addr) { ptr in
                        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                            sendto(fd, raw.baseAddress, raw.count, 0, sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
                        }
                    }
                }
                if sent == packet.count { ok = true }
            }
        }
        sendTo("255.255.255.255")
        if let ip = address.nonEmptyTrimmed, ip != "255.255.255.255" { sendTo(ip) }
        return ok
    }
}
