//
//  PairingService.swift
//  MoonArc for macOS
//
//  Drives moonlight-common-c's pairing state machine (LiAllocatePairingContext /
//  LiNextPairingStep) over URLSession. Supports classic PIN pairing and Apollo
//  OTP pairing (art:// links with pin + passphrase → otpauth hash).
//

import Foundation
import CryptoKit

enum PairingPhase: String {
    case preparing
    case serverinfo
    case certificate
    case challenge
    case secret
    case finalizing
    case done
}

enum PairingResult {
    case success(serverCertPEM: String, serverID: String?)
    case failure(status: Int32, detail: String?)
    case cancelled
}

final class PairingService {
    let address: String
    let httpPort: Int
    let httpsPort: Int
    let pin: String
    let passphrase: String?
    let appVersion: String
    let serverState: String?
    let expectedServerID: String?
    /// SHA-256 of the server certificate announced by a pairing link (hex), if any.
    let expectedFingerprint: String?
    let deviceName: String

    init(address: String,
         httpPort: Int,
         httpsPort: Int,
         pin: String,
         passphrase: String? = nil,
         appVersion: String,
         serverState: String? = nil,
         expectedServerID: String? = nil,
         expectedFingerprint: String? = nil,
         deviceName: String = "MoonArc Mac") {
        self.address = address
        self.httpPort = httpPort
        self.httpsPort = httpsPort
        self.pin = pin
        self.passphrase = passphrase
        self.appVersion = appVersion
        self.serverState = serverState
        self.expectedServerID = expectedServerID
        self.expectedFingerprint = expectedFingerprint
        self.deviceName = deviceName
    }

    static func generatePIN(length: Int = 4) -> String {
        if let raw = LiGeneratePairingPin() {
            defer { LiFreePairingPin(raw) }
            let pin = String(cString: raw)
            if !pin.isEmpty { return pin }
        }
        return String(format: "%04d", Int.random(in: 0...9999))
    }

    private static func strdupOpt(_ value: String?) -> UnsafeMutablePointer<CChar>? {
        guard let value = value, !value.isEmpty else { return nil }
        return strdup(value)
    }

    /// Percent-encodes the device name for the pairing query (m-c passes it through).
    private static func encodeDeviceName(_ name: String) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return name.addingPercentEncoding(withAllowedCharacters: allowed) ?? "MoonArc-Mac"
    }

    func run(progress: @escaping (PairingPhase) -> Void) async -> PairingResult {
        progress(.preparing)
        guard let client = CredentialStore.shared.ensureClientCredential() else {
            return .failure(status: Int32(LI_PS_CRYPTO_ERROR), detail: "Could not create the client certificate")
        }

        let cPin = PairingService.strdupOpt(pin)
        let cCert = PairingService.strdupOpt(client.certPEM)
        let cKey = PairingService.strdupOpt(client.keyPEM)
        let cUID = PairingService.strdupOpt(CredentialStore.shared.deviceID)
        let cName = PairingService.strdupOpt(PairingService.encodeDeviceName(deviceName))
        let cVersion = PairingService.strdupOpt(appVersion)
        let cExpected = PairingService.strdupOpt(expectedServerID)
        let cAddress = PairingService.strdupOpt(address)
        defer {
            [cPin, cCert, cKey, cUID, cName, cVersion, cExpected, cAddress].forEach { ptr in
                if let ptr = ptr { free(UnsafeMutableRawPointer(ptr)) }
            }
        }

        var config = PAIRING_CONFIG()
        config.pin = UnsafePointer(cPin)
        config.clientCertPem = UnsafePointer(cCert)
        config.clientKeyPem = UnsafePointer(cKey)
        config.uniqueId = UnsafePointer(cUID)
        config.clientDeviceName = UnsafePointer(cName)
        config.appVersion = UnsafePointer(cVersion)
        config.expectedServerId = UnsafePointer(cExpected)
        config.serverAddress = UnsafePointer(cAddress)
        config.httpsPort = UInt16(max(0, min(65535, httpsPort)))

        guard let ctx = withUnsafePointer(to: &config, { LiAllocatePairingContext($0) }) else {
            return .failure(status: Int32(LI_PS_FAILED), detail: "Could not initialise pairing")
        }
        defer { LiFreePairingContext(ctx) }

        var previousBody: Data?
        var pinnedPEM: String?
        var transportError: String?
        var lastPhase: PairingPhase = .serverinfo

        while !Task.isCancelled {
            var requestPtr: PHTTP_REQUEST_DATA?
            let status: Int32
            if let body = previousBody, !body.isEmpty {
                status = body.withUnsafeBytes { raw -> Int32 in
                    let ptr = raw.bindMemory(to: UInt8.self).baseAddress
                    return LiNextPairingStep(ctx, &requestPtr, ptr, body.count)
                }
            } else {
                status = LiNextPairingStep(ctx, &requestPtr, nil, 0)
            }

            if status != Int32(LI_PS_SEND_REQ) {
                return finish(status: status, pinnedPEM: pinnedPEM, transportError: transportError, progress: progress)
            }
            guard let req = requestPtr else {
                return finish(status: Int32(LI_PS_FAILED), pinnedPEM: pinnedPEM, transportError: transportError, progress: progress)
            }
            defer { LiFreeHttpRequestData(req) }

            let path = req.pointee.path.map { String(cString: $0) } ?? ""
            let query = req.pointee.query.map { String(cString: $0) } ?? ""
            let phase = PairingService.phase(forPath: path, query: query)
            if phase != lastPhase {
                lastPhase = phase
                progress(phase)
            }

            do {
                let response = try await PairingTransport.send(address: address,
                                                               httpPort: httpPort,
                                                               httpsPort: httpsPort,
                                                               request: req.pointee,
                                                               client: client,
                                                               pinnedCertPEM: pinnedPEM,
                                                               pin: pin,
                                                               passphrase: passphrase)
                if let pem = response.pinnedCertPEM {
                    pinnedPEM = pem
                } else if let unverified = req.pointee.unverifiedCertPem {
                    pinnedPEM = String(cString: unverified)
                }
                let body = response.data
                // HTTP error pages (e.g. 401/500 without an XML body) are still fed back:
                // the state machine inspects the XML and reports SERVER_ERROR/INVALID_RESP.
                previousBody = body
            } catch {
                if Task.isCancelled { return .cancelled }
                // Transport failure: pass NULL so the state machine can run /unpair cleanup.
                if transportError == nil {
                    transportError = (error as? ServerClientError)?.errorDescription ?? error.localizedDescription
                }
                previousBody = nil
            }
        }
        return .cancelled
    }

    private static func phase(forPath path: String, query: String) -> PairingPhase {
        if path == "/serverinfo" { return .serverinfo }
        if path == "/pair" {
            if query.contains("phrase=getservercert") { return .certificate }
            if query.contains("phrase=clientchallenge") { return .challenge }
            if query.contains("phrase=serverchallengeresp") { return .challenge }
            if query.contains("phrase=clientpairingsecret") { return .secret }
            if query.contains("phrase=pairchallenge") { return .finalizing }
        }
        return .finalizing
    }

    private func finish(status: Int32, pinnedPEM: String?, transportError: String?, progress: @escaping (PairingPhase) -> Void) -> PairingResult {
        if status == Int32(LI_PS_OK) {
            guard let pem = pinnedPEM, !pem.isEmpty else {
                return .failure(status: Int32(LI_PS_CRYPTO_ERROR), detail: "The PC did not present a self-signed certificate")
            }
            if let expected = expectedFingerprint, !expected.isEmpty {
                // The link pinned a certificate: refuse a host that presented another one.
                let wanted = expected.lowercased().filter { $0.isHexDigit }
                let actual = TLSMaterial.der(fromPEM: pem).map { der in
                    SHA256.hash(data: der).map { String(format: "%02x", $0) }.joined()
                }
                guard actual == wanted else {
                    return .failure(status: Int32(LI_PS_SERVER_ID_MISMATCH), detail: nil)
                }
            }
            progress(.done)
            let serverID = CredentialStore.shared.computeServerID(certPEM: pem, address: address, httpsPort: UInt16(max(0, min(65535, httpsPort))))
            return .success(serverCertPEM: pem, serverID: serverID)
        }
        return .failure(status: status, detail: transportError)
    }

    /// Human message key for a pairing failure (UI resolves via Strings).
    static func failureKey(status: Int32) -> String {
        switch status {
        case Int32(LI_PS_INCORRECT_PIN): return "pair.err.pin"
        case Int32(LI_PS_ALREADY_IN_PROGRESS): return "pair.err.inProgress"
        case Int32(LI_PS_SERVER_ID_MISMATCH): return "pair.err.identity"
        case Int32(LI_PS_CRYPTO_ERROR): return "pair.err.crypto"
        case Int32(LI_PS_INVALID_RESP): return "pair.err.invalidResponse"
        case Int32(LI_PS_MISSING_RESP): return "pair.err.noResponse"
        case Int32(LI_PS_SERVER_ERROR): return "pair.err.declined"
        default: return "pair.err.failed"
        }
    }
}
