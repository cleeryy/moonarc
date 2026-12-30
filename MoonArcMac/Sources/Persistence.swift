//
//  Persistence.swift
//  MoonArc for macOS
//
//  JSON storage under ~/Library/Application Support/MoonArcMac:
//    hosts.json, settings.json, credentials/{client_cert.pem, client_key.pem,
//    device_id.txt, server_<uuid>.pem}
//

import Foundation
import Security
import CryptoKit

// MARK: - Paths

enum AppPaths {
    static var baseDirectory: URL {
        if let override = ProcessInfo.processInfo.environment["MOONARC_DATA_DIR"], !override.isEmpty {
            let url = URL(fileURLWithPath: override, isDirectory: true)
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return support.appendingPathComponent("MoonArcMac", isDirectory: true)
    }

    static var hostsFile: URL { baseDirectory.appendingPathComponent("hosts.json") }
    static var settingsFile: URL { baseDirectory.appendingPathComponent("settings.json") }
    static var credentialsDirectory: URL { baseDirectory.appendingPathComponent("credentials", isDirectory: true) }
    static var clientCertFile: URL { credentialsDirectory.appendingPathComponent("client_cert.pem") }
    static var clientKeyFile: URL { credentialsDirectory.appendingPathComponent("client_key.pem") }
    static var deviceIDFile: URL { credentialsDirectory.appendingPathComponent("device_id.txt") }
    static var streamKeysFile: URL { baseDirectory.appendingPathComponent("stream_keys.json") }

    static func serverCertFile(for hostID: UUID) -> URL {
        credentialsDirectory.appendingPathComponent("server_\(hostID.uuidString).pem")
    }

    static func ensureDirectories() {
        let fm = FileManager.default
        try? fm.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try? fm.createDirectory(at: credentialsDirectory, withIntermediateDirectories: true)
    }

    static var iCloudDriveMoonArcDirectory: URL? {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let drive = home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
        guard FileManager.default.fileExists(atPath: drive.path) else { return nil }
        return drive.appendingPathComponent("MoonArc", isDirectory: true)
    }
}

// MARK: - JSON store

enum JSONStore {
    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }

    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    static func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? decoder().decode(type, from: data)
    }

    @discardableResult
    static func save<T: Encodable>(_ value: T, to url: URL) -> Bool {
        AppPaths.ensureDirectories()
        do {
            let data = try encoder().encode(value)
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            NSLog("MoonArcMac: failed to save %@: %@", url.lastPathComponent, String(describing: error))
            return false
        }
    }
}

// MARK: - Settings store

final class SettingsStore {
    static let shared = SettingsStore()

    var settings: AppSettings

    private init() {
        if let loaded = JSONStore.load(AppSettings.self, from: AppPaths.settingsFile) {
            settings = loaded
            settings.normalize()
        } else {
            settings = AppSettings()
        }
    }

    func save() {
        settings.normalize()
        JSONStore.save(settings, to: AppPaths.settingsFile)
    }

    func reset() {
        let language = settings.language
        settings = AppSettings()
        settings.language = language
        save()
    }
}

// MARK: - Hosts store

final class HostsStore {
    static let shared = HostsStore()
    private(set) var hosts: [Host] = []

    private init() {
        load()
    }

    func load() {
        hosts = JSONStore.load([Host].self, from: AppPaths.hostsFile) ?? []
    }

    func save(_ newHosts: [Host]) {
        hosts = newHosts
        JSONStore.save(hosts, to: AppPaths.hostsFile)
    }
}

// MARK: - TLS helpers

enum TLSMaterial {
    static func der(fromPEM pem: String) -> Data? {
        var out: UnsafeMutablePointer<UInt8>?
        var len: Int = 0
        let rc = pem.withCString { moonarc_pem_to_der($0, &out, &len) }
        guard rc == 0, let ptr = out, len > 0 else { return nil }
        defer { moonarc_free(ptr) }
        return Data(bytes: ptr, count: len)
    }

    static func pemToDERFromData(_ data: Data) -> Data? {
        guard let pem = String(data: data, encoding: .utf8) else { return nil }
        return der(fromPEM: pem)
    }

    /// Builds an in-memory SecIdentity from PEM certificate + private key via PKCS#12
    /// (no keychain item is created).
    static func identity(certPEM: String, keyPEM: String) -> (SecIdentity, [SecCertificate])? {
        var out: UnsafeMutablePointer<UInt8>?
        var len: Int = 0
        let password = "moonarc-transient"
        let rc = certPEM.withCString { certPtr in
            keyPEM.withCString { keyPtr in
                password.withCString { passPtr in
                    moonarc_pkcs12_from_pem(certPtr, keyPtr, passPtr, &out, &len)
                }
            }
        }
        guard rc == 0, let ptr = out, len > 0 else { return nil }
        defer { moonarc_free(ptr) }
        let data = Data(bytes: ptr, count: len)
        let options = [kSecImportExportPassphrase as String: password] as CFDictionary
        var items: CFArray?
        // SecPKCS12Import may report errSecDecode while still returning the identity
        // (seen on macOS 26 with OpenSSL 3 PKCS#12 blobs), so inspect the items directly.
        _ = SecPKCS12Import(data as CFData, options, &items)
        guard let array = items as? [[String: Any]],
              let first = array.first,
              let identityRef = first[kSecImportItemIdentity as String] else {
            return nil
        }
        let identity = identityRef as! SecIdentity
        var certs: [SecCertificate] = []
        if let chain = first[kSecImportItemCertChain as String] as? [SecCertificate] {
            certs = chain
        }
        return (identity, certs)
    }
}

/// Cached client credential (PEM + lazily built SecIdentity).
final class ClientCredential {
    let certPEM: String
    let keyPEM: String
    private var cachedIdentity: (SecIdentity, [SecCertificate])?
    private let lock = NSLock()

    init(certPEM: String, keyPEM: String) {
        self.certPEM = certPEM
        self.keyPEM = keyPEM
    }

    func identity() -> (SecIdentity, [SecCertificate])? {
        lock.lock()
        defer { lock.unlock() }
        if let cached = cachedIdentity { return cached }
        let built = TLSMaterial.identity(certPEM: certPEM, keyPEM: keyPEM)
        cachedIdentity = built
        return built
    }
}

// MARK: - Credential store

final class CredentialStore {
    static let shared = CredentialStore()
    private var cachedClient: ClientCredential?
    private var cachedDeviceID: String?
    /// Guards the lazy caches: requests for several hosts run concurrently.
    private let lock = NSRecursiveLock()

    private init() {}

    /// Stable 16-character hex client id (`uniqueid`).
    var deviceID: String {
        lock.lock()
        defer { lock.unlock() }
        if let id = cachedDeviceID { return id }
        AppPaths.ensureDirectories()
        if let existing = try? String(contentsOf: AppPaths.deviceIDFile, encoding: .utf8) {
            let trimmed = existing.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.count == 16 {
                cachedDeviceID = trimmed
                return trimmed
            }
        }
        let id = CredentialStore.generateDeviceID()
        try? id.write(to: AppPaths.deviceIDFile, atomically: true, encoding: .utf8)
        cachedDeviceID = id
        return id
    }

    static func generateDeviceID() -> String {
        var bytes = [UInt8](repeating: 0, count: 8)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02X", $0) }.joined()
    }

    var clientCredential: ClientCredential? {
        lock.lock()
        defer { lock.unlock() }
        if let cached = cachedClient { return cached }
        AppPaths.ensureDirectories()
        if let cert = try? String(contentsOf: AppPaths.clientCertFile, encoding: .utf8),
           let key = try? String(contentsOf: AppPaths.clientKeyFile, encoding: .utf8),
           !cert.isEmpty, !key.isEmpty {
            let cred = ClientCredential(certPEM: cert, keyPEM: key)
            cachedClient = cred
            return cred
        }
        return nil
    }

    /// Loads the client keypair, generating an RSA-2048 pair with m-c's helper on first use.
    @discardableResult
    func ensureClientCredential() -> ClientCredential? {
        lock.lock()
        defer { lock.unlock() }
        if let existing = clientCredential { return existing }
        AppPaths.ensureDirectories()
        let pair: PCLIENT_KEYPAIR? = "RSA".withCString { alg in
            "2048".withCString { param in
                "MoonArc".withCString { cn in
                    var config = CLIENT_KEYPAIR_CONFIG()
                    config.algorithm = alg
                    config.parameter = param
                    config.commonName = cn
                    config.validityDays = 7300
                    return LiGenerateClientKeyPair(&config)
                }
            }
        }
        guard let pair = pair else {
            return nil
        }
        defer { LiFreeClientKeyPair(pair) }
        guard let certPtr = pair.pointee.clientCertPem, let keyPtr = pair.pointee.clientKeyPem else { return nil }
        let cert = String(cString: certPtr)
        let key = String(cString: keyPtr)
        // The private key is created owner-only, and a failed write fails the call: a keypair
        // that is not on disk would make a pairing vanish at the next launch.
        let fm = FileManager.default
        try? fm.removeItem(at: AppPaths.clientKeyFile)
        guard fm.createFile(atPath: AppPaths.clientKeyFile.path, contents: Data(key.utf8),
                            attributes: [.posixPermissions: 0o600]) else { return nil }
        do {
            try cert.write(to: AppPaths.clientCertFile, atomically: true, encoding: .utf8)
        } catch {
            try? fm.removeItem(at: AppPaths.clientKeyFile)
            return nil
        }
        let cred = ClientCredential(certPEM: cert, keyPEM: key)
        cachedClient = cred
        return cred
    }

    func storeServerCert(pem: String, for hostID: UUID) {
        AppPaths.ensureDirectories()
        try? pem.write(to: AppPaths.serverCertFile(for: hostID), atomically: true, encoding: .utf8)
    }

    func serverCertPEM(for hostID: UUID) -> String? {
        guard let pem = try? String(contentsOf: AppPaths.serverCertFile(for: hostID), encoding: .utf8), !pem.isEmpty else {
            return nil
        }
        return pem
    }

    func removeServerCert(for hostID: UUID) {
        try? FileManager.default.removeItem(at: AppPaths.serverCertFile(for: hostID))
    }

    /// Host server identity (stored as lowercase hex SHA-256 of the cert SPKI via m-c).
    func computeServerID(certPEM: String, address: String? = nil, httpsPort: UInt16 = 0) -> String? {
        var identityPtr: PSERVER_IDENTITY?
        let rc = certPEM.withCString { pemPtr in
            if let address = address {
                return address.withCString { addrPtr in
                    LiComputeServerIdentityFromCert(pemPtr, addrPtr, httpsPort, &identityPtr)
                }
            }
            return LiComputeServerIdentityFromCert(pemPtr, nil, 0, &identityPtr)
        }
        guard rc >= 0, let identity = identityPtr else { return nil }
        defer { LiFreeServerIdentity(identity) }
        guard let sid = identity.pointee.serverId else { return nil }
        return String(cString: sid)
    }
}
