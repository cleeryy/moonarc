//
//  ApolloProtocol.swift
//  MoonArc for macOS
//
//  Pure protocol helpers: art:// pairing links, art://launch / .art files,
//  Apollo OTP hashing, /serverinfo and /applist XML parsing, and /launch URL
//  construction. No UI, no sockets — everything here is unit-testable.
//

import Foundation
import CryptoKit

// MARK: - Errors

enum ArtLinkError: String, Error, Equatable {
    case empty, malformed, tooLong, wrongScheme, unsafeComponents, invalidAction
    case missingHost, invalidHost, invalidPort, invalidOTP, otpExpired
    case invalidCertificate, invalidName, invalidUUID, invalidExpiry
    case unknownField, duplicateField, invalidPassphrase

    var messageKey: String { "linkErr.\(rawValue)" }
}

enum ArtLaunchError: String, Error, Equatable {
    case empty, malformed, launchTooLong = "launchTooLong", fileTooLarge, binary
    case wrongScheme, invalidAction, unsafeComponents, unknownField, duplicateField
    case missingHost, missingApp, invalidHost, invalidAppID, invalidUUID, invalidName

    var messageKey: String { "linkErr.\(rawValue)" }
}

// MARK: - art:// pairing links

private let artLinkMaxLength = 1024
private let artOTPMinLength = 4
private let artOTPMaxLength = 8

private func artTrim(_ value: String?) -> String {
    (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
}

private func artHasControlOrNewline(_ value: String) -> Bool {
    if value.isEmpty { return false }
    if value.rangeOfCharacter(from: .controlCharacters) != nil { return true }
    if value.rangeOfCharacter(from: .newlines) != nil { return true }
    return false
}

private func artAllDigits(_ value: String) -> Bool {
    !value.isEmpty && value.allSatisfy { $0.isNumber && $0.isASCII }
}

private func artAllHex(_ value: String) -> Bool {
    !value.isEmpty && value.allSatisfy { $0.isHexDigit && $0.isASCII }
}

func normalizedFingerprint(_ raw: String?) -> String? {
    guard let raw = raw else { return nil }
    var hex = ""
    for ch in raw {
        if ch == ":" || ch == " " || ch == "\t" { continue }
        guard ch.isHexDigit, ch.isASCII else { return nil }
        hex.append(Character(ch.lowercased()))
    }
    return hex.count == 64 ? hex : nil
}

func normalizedUUID(_ raw: String?) -> String? {
    let value = artTrim(raw)
    if value.count == 32 {
        guard artAllHex(value) else { return nil }
        let lower = value.lowercased()
        let idx = lower.startIndex
        func sub(_ a: Int, _ b: Int) -> String { String(lower[lower.index(idx, offsetBy: a)..<lower.index(idx, offsetBy: b)]) }
        return "\(sub(0, 8))-\(sub(8, 12))-\(sub(12, 16))-\(sub(16, 20))-\(sub(20, 32))"
    }
    guard value.count == 36 else { return nil }
    let chars = Array(value)
    for (i, ch) in chars.enumerated() {
        if i == 8 || i == 13 || i == 18 || i == 23 {
            if ch != "-" { return nil }
        } else if !(ch.isHexDigit && ch.isASCII) {
            return nil
        }
    }
    return value.lowercased()
}

func isValidPairHost(_ host: String?) -> Bool {
    guard let host = host else { return false }
    if host.isEmpty || host.count > 253 { return false }
    if host.hasPrefix(".") || host.hasSuffix(".") || host.contains("..") { return false }
    let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-")
    if host.rangeOfCharacter(from: allowed.inverted) != nil { return false }
    let labels = host.components(separatedBy: ".")
    if labels.isEmpty { return false }
    var allLabelsNumeric = true
    for label in labels {
        if label.isEmpty || label.count > 63 { return false }
        if label.hasPrefix("-") || label.hasSuffix("-") { return false }
        if !artAllDigits(label) { allLabelsNumeric = false }
    }
    if allLabelsNumeric {
        if labels.count != 4 { return false }
        for octet in labels {
            if octet.count > 1 && octet.hasPrefix("0") { return false }
            guard let v = Int(octet), (0...255).contains(v) else { return false }
        }
        return true
    }
    if artAllDigits(labels.last ?? "") { return false }
    return true
}

struct ArtPairLink: Equatable {
    var error: ArtLinkError?
    var errorField: String?
    var raw: String = ""
    var host: String?
    var port: Int = 47989
    var portExplicit: Bool = false
    var otp: String?
    var passphrase: String?
    var fingerprint: String?
    var name: String?
    var uuid: String?
    var expiry: Date?

    var isValid: Bool { error == nil && error(at: Date()) == nil }
    var hasOTP: Bool { !(otp ?? "").isEmpty }
    var hasPassphrase: Bool { !(passphrase ?? "").isEmpty }

    func error(at date: Date) -> ArtLinkError? {
        if let error = error { return error }
        if let expiry = expiry, hasOTP, date.timeIntervalSince(expiry) >= 0 { return .otpExpired }
        return nil
    }

    var displayHost: String { "\(host ?? ""):\(port)" }

    var displayOTP: String {
        guard let otp = otp, !otp.isEmpty else { return "" }
        if otp.count == 6 {
            return "\(otp.prefix(3)) \(otp.suffix(3))"
        }
        if otp.count == 8 {
            return "\(otp.prefix(4)) \(otp.suffix(4))"
        }
        return otp
    }

    static let pairingFieldKeys: Set<String> = ["host", "port", "otp", "code", "pin", "passphrase", "cert", "fingerprint", "name", "uuid", "exp"]

    static func parse(_ string: String?) -> ArtPairLink {
        var link = ArtPairLink()
        let trimmed = artTrim(string)
        link.raw = trimmed
        if trimmed.isEmpty { link.error = .empty; return link }
        if trimmed.count > artLinkMaxLength { link.error = .tooLong; return link }
        if artHasControlOrNewline(trimmed) { link.error = .malformed; return link }
        guard let schemeRange = trimmed.range(of: "://") else {
            link.error = trimmed.contains(" ") ? .malformed : .wrongScheme
            return link
        }
        let afterScheme = String(trimmed[schemeRange.upperBound...])

        // Raw authority checks before URLComponents (which silently tolerates bad ports).
        let rawAuthority: String = {
            if let end = afterScheme.rangeOfCharacter(from: CharacterSet(charactersIn: "/?#")) {
                return String(afterScheme[..<end.lowerBound])
            }
            return afterScheme
        }()
        if !rawAuthority.isEmpty, !rawAuthority.contains("@") {
            let parts = rawAuthority.components(separatedBy: ":")
            if parts.count > 2 {
                link.error = parts.first?.lowercased() == "pair" ? .invalidPort : .invalidHost
                return link
            }
            if parts.count == 2, parts.first?.lowercased() != "pair" {
                let rawPort = parts[1]
                guard !rawPort.isEmpty, rawPort.count <= 5, artAllDigits(rawPort), let p = Int(rawPort), (1...65535).contains(p) else {
                    link.error = .invalidPort
                    return link
                }
            }
        }

        guard let comps = URLComponents(string: trimmed) else { link.error = .malformed; return link }
        guard let scheme = comps.scheme, !scheme.isEmpty else { link.error = .malformed; return link }
        if scheme.lowercased() != "art" { link.error = .wrongScheme; return link }
        if comps.user != nil || comps.password != nil || comps.fragment != nil { link.error = .unsafeComponents; return link }
        let path = comps.percentEncodedPath
        if !(path.isEmpty || path == "/" || path.lowercased() == "/pair") { link.error = .invalidAction; return link }

        if artHasControlOrNewline(rawAuthority) || rawAuthority.rangeOfCharacter(from: .whitespacesAndNewlines) != nil {
            link.error = .malformed
            return link
        }
        if rawAuthority.contains("@") { link.error = .unsafeComponents; return link }

        var authorityHost: String?
        var authorityPortRaw: String?
        if !rawAuthority.isEmpty {
            if rawAuthority.hasPrefix("[") { link.error = .invalidHost; return link }
            let parts = rawAuthority.components(separatedBy: ":")
            if parts.count > 2 { link.error = .invalidHost; return link }
            authorityHost = parts.first
            if parts.count == 2 { authorityPortRaw = parts[1] }
            if (authorityHost ?? "").isEmpty { link.error = .invalidHost; return link }
        }
        let pairAuthority = (authorityHost ?? "").lowercased() == "pair" && !(authorityHost ?? "").isEmpty
        if pairAuthority && authorityPortRaw != nil { link.error = .invalidPort; return link }

        var hostValue: String?
        var portValue: String?
        var otpValue: String?
        var passphraseValue: String?
        var certValue: String?
        var nameValue: String?
        var uuidValue: String?
        var expValue: String?
        var seen = Set<String>()

        if let rawQuery = comps.percentEncodedQuery, !rawQuery.isEmpty {
            guard let items = comps.queryItems else { link.error = .malformed; return link }
            for item in items {
                let rawName = item.name
                if rawName.isEmpty { link.error = .malformed; return link }
                if artHasControlOrNewline(rawName) { link.error = .unsafeComponents; return link }
                let key = rawName.lowercased()
                let value = item.value ?? ""
                if artHasControlOrNewline(value) { link.error = .unsafeComponents; link.errorField = key; return link }
                let canonical: String
                switch key {
                case "host": canonical = "host"
                case "port": canonical = "port"
                case "otp", "code", "pin": canonical = "otp"
                case "passphrase": canonical = "passphrase"
                case "cert", "fingerprint": canonical = "cert"
                case "name": canonical = "name"
                case "uuid": canonical = "uuid"
                case "exp": canonical = "exp"
                default:
                    link.error = .unknownField
                    link.errorField = key
                    return link
                }
                if seen.contains(canonical) {
                    link.error = .duplicateField
                    link.errorField = canonical
                    return link
                }
                seen.insert(canonical)
                let trimmedValue = artTrim(value)
                switch canonical {
                case "host": hostValue = trimmedValue
                case "port": portValue = trimmedValue
                case "otp": otpValue = trimmedValue
                case "passphrase": passphraseValue = trimmedValue
                case "cert": certValue = trimmedValue
                case "name": nameValue = trimmedValue
                case "uuid": uuidValue = trimmedValue
                case "exp": expValue = trimmedValue
                default: break
                }
            }
        }

        // Resolve host
        let resolvedHost: String
        if pairAuthority || authorityHost == nil {
            guard let h = hostValue, !h.isEmpty else { link.error = .missingHost; return link }
            resolvedHost = h
        } else {
            if hostValue != nil { link.error = .duplicateField; link.errorField = "host"; return link }
            resolvedHost = authorityHost ?? ""
        }
        guard isValidPairHost(resolvedHost) else { link.error = .invalidHost; return link }

        // Resolve port
        var resolvedPort = 47989
        var portExplicit = false
        if let rawPort = authorityPortRaw, !pairAuthority {
            if portValue != nil { link.error = .duplicateField; link.errorField = "port"; return link }
            guard !rawPort.isEmpty, rawPort.count <= 5, artAllDigits(rawPort), let p = Int(rawPort), (1...65535).contains(p) else {
                link.error = .invalidPort
                return link
            }
            resolvedPort = p
            portExplicit = true
        }
        if let rawPort = portValue {
            guard !rawPort.isEmpty, rawPort.count <= 5, artAllDigits(rawPort), let p = Int(rawPort), (1...65535).contains(p) else {
                link.error = .invalidPort
                return link
            }
            resolvedPort = p
            portExplicit = true
        }

        // OTP
        var resolvedOTP: String?
        if let otp = otpValue {
            guard artAllDigits(otp), otp.count >= artOTPMinLength, otp.count <= artOTPMaxLength else {
                link.error = .invalidOTP
                return link
            }
            resolvedOTP = otp
        }

        // Passphrase
        var resolvedPassphrase: String?
        if let phrase = passphraseValue {
            let alnum = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
            let alnumOnly = !phrase.isEmpty && phrase.rangeOfCharacter(from: alnum.inverted) == nil
            guard alnumOnly, phrase.count >= 4, phrase.count <= 64 else {
                link.error = .invalidPassphrase
                return link
            }
            resolvedPassphrase = phrase
        }

        // Expiry
        var resolvedExpiry: Date?
        if let exp = expValue {
            guard resolvedOTP != nil else { link.error = .invalidExpiry; return link }
            guard exp.count >= 9, exp.count <= 12, artAllDigits(exp), let stamp = Double(exp), stamp >= 946684800, stamp <= 4102444800 else {
                link.error = .invalidExpiry
                return link
            }
            resolvedExpiry = Date(timeIntervalSince1970: stamp)
        }

        // Fingerprint
        var resolvedFingerprint: String?
        if let cert = certValue {
            guard let normalized = normalizedFingerprint(cert) else { link.error = .invalidCertificate; return link }
            resolvedFingerprint = normalized
        }

        // Name
        var resolvedName: String?
        if let name = nameValue {
            guard !name.isEmpty, name.count <= 64, !artHasControlOrNewline(name) else {
                link.error = .invalidName
                return link
            }
            resolvedName = name
        }

        // Host UUID
        var resolvedUUID: String?
        if let uuid = uuidValue {
            guard let normalized = normalizedUUID(uuid) else { link.error = .invalidUUID; return link }
            resolvedUUID = normalized
        }

        link.host = resolvedHost
        link.port = resolvedPort
        link.portExplicit = portExplicit
        link.otp = resolvedOTP
        link.passphrase = resolvedPassphrase
        link.fingerprint = resolvedFingerprint
        link.name = resolvedName
        link.uuid = resolvedUUID
        link.expiry = resolvedExpiry
        return link
    }
}

// MARK: - art://launch and .art files

struct ArtLaunchLink: Equatable {
    var error: ArtLaunchError?
    var errorField: String?
    var raw: String = ""
    var hostUUID: String?
    var hostName: String?
    var appUUID: String?
    var appID: String?
    var appName: String?
    var fromFile: Bool = false

    var isValid: Bool { error == nil }

    static func normalizedHostUUID(_ raw: String?) -> String? {
        let value = artTrim(raw)
        if value.isEmpty { return nil }
        if value.count == 32 || value.count == 36, let uuid = normalizedUUID(value) { return uuid }
        if value.count >= 8, value.count <= 64, artAllHex(value) { return value.lowercased() }
        return nil
    }

    private static func validate(hostUUIDRaw: String?, hostNameRaw: String?, appUUIDRaw: String?, appIDRaw: String?, appNameRaw: String?) -> ArtLaunchLink {
        var out = ArtLaunchLink()
        if let raw = hostUUIDRaw {
            guard let uuid = normalizedHostUUID(raw) else { out.error = .invalidUUID; out.errorField = "host_uuid"; return out }
            out.hostUUID = uuid
        }
        if let raw = hostNameRaw {
            let name = artTrim(raw)
            if !name.isEmpty {
                guard name.count <= 128, !artHasControlOrNewline(name) else { out.error = .invalidName; out.errorField = "host_name"; return out }
                out.hostName = name
            }
        }
        guard !(out.hostUUID ?? "").isEmpty || !(out.hostName ?? "").isEmpty else {
            out.error = .missingHost; out.errorField = "host_uuid"; return out
        }

        if let raw = appUUIDRaw {
            guard let uuid = normalizedUUID(raw) else { out.error = .invalidUUID; out.errorField = "app_uuid"; return out }
            out.appUUID = uuid
        }
        if let raw = appIDRaw {
            let id = artTrim(raw)
            if !id.isEmpty {
                guard id.count <= 10, artAllDigits(id) else { out.error = .invalidAppID; out.errorField = "app_id"; return out }
                out.appID = id
            }
        }
        if let raw = appNameRaw {
            let name = artTrim(raw)
            if !name.isEmpty {
                guard name.count <= 128, !artHasControlOrNewline(name) else { out.error = .invalidName; out.errorField = "app_name"; return out }
                out.appName = name
            }
        }
        guard !(out.appUUID ?? "").isEmpty || !(out.appID ?? "").isEmpty else {
            out.error = .missingApp; out.errorField = "app_uuid"; return out
        }
        return out
    }

    static func parseURLString(_ string: String?) -> ArtLaunchLink {
        var link = ArtLaunchLink()
        let trimmed = artTrim(string)
        link.raw = trimmed
        if trimmed.isEmpty { link.error = .empty; return link }
        if trimmed.count > artLinkMaxLength { link.error = .launchTooLong; return link }
        if artHasControlOrNewline(trimmed) { link.error = .unsafeComponents; return link }
        guard let comps = URLComponents(string: trimmed) else { link.error = .malformed; return link }
        guard let scheme = comps.scheme, !scheme.isEmpty else { link.error = .malformed; return link }
        if scheme.lowercased() != "art" { link.error = .wrongScheme; return link }
        if (comps.host ?? "").lowercased() != "launch" { link.error = .invalidAction; return link }
        if comps.user != nil || comps.password != nil || comps.port != nil || comps.fragment != nil {
            link.error = .unsafeComponents
            return link
        }
        let path = comps.percentEncodedPath
        if !(path.isEmpty || path == "/") { link.error = .invalidAction; return link }

        var values: [String: String] = [:]
        if let rawQuery = comps.percentEncodedQuery, !rawQuery.isEmpty {
            guard let items = comps.queryItems else { link.error = .malformed; return link }
            for item in items {
                let rawName = item.name
                if rawName.isEmpty { link.error = .malformed; return link }
                if artHasControlOrNewline(rawName) { link.error = .unsafeComponents; return link }
                let key = rawName.lowercased()
                let value = item.value ?? ""
                if artHasControlOrNewline(value) { link.error = .unsafeComponents; link.errorField = key; return link }
                guard ["host_uuid", "host_name", "app_uuid", "app_id", "app_name"].contains(key) else {
                    link.error = .unknownField
                    link.errorField = key
                    return link
                }
                if values[key] != nil {
                    link.error = .duplicateField
                    link.errorField = key
                    return link
                }
                values[key] = value
            }
        }
        let validated = validate(hostUUIDRaw: values["host_uuid"], hostNameRaw: values["host_name"],
                                 appUUIDRaw: values["app_uuid"], appIDRaw: values["app_id"], appNameRaw: values["app_name"])
        link.error = validated.error
        link.errorField = validated.errorField
        link.hostUUID = validated.hostUUID
        link.hostName = validated.hostName
        link.appUUID = validated.appUUID
        link.appID = validated.appID
        link.appName = validated.appName
        return link
    }

    static func parseFileData(_ data: Data?) -> ArtLaunchLink {
        var link = ArtLaunchLink()
        link.fromFile = true
        guard let data = data, !data.isEmpty else { link.error = .empty; return link }
        if data.count > 65536 { link.error = .fileTooLarge; return link }
        if data.contains(0) { link.error = .binary; return link }
        guard var text = String(data: data, encoding: .utf8) else { link.error = .binary; return link }
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        link.raw = text

        var values: [String: String] = [:]
        var fieldCount = 0
        let lines = text.components(separatedBy: .newlines)
        for (index, rawLine) in lines.enumerated() {
            let line = artTrim(rawLine)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let whereField = "line \(index + 1)"
            guard line.hasPrefix("["), let close = line.firstIndex(of: "]"), line.distance(from: line.startIndex, to: close) >= 2 else {
                link.error = .malformed
                link.errorField = whereField
                return link
            }
            let key = artTrim(String(line[line.index(after: line.startIndex)..<close])).lowercased()
            let value = artTrim(String(line[line.index(after: close)...]))
            if key.isEmpty { link.error = .malformed; link.errorField = whereField; return link }
            if artHasControlOrNewline(value) { link.error = .unsafeComponents; link.errorField = key; return link }
            guard ["host_uuid", "host_name", "app_uuid", "app_id", "app_name"].contains(key) else {
                link.error = .unknownField
                link.errorField = key
                return link
            }
            if values[key] != nil { link.error = .duplicateField; link.errorField = key; return link }
            values[key] = value
            fieldCount += 1
        }
        if fieldCount == 0 { link.error = .empty; return link }
        let validated = validate(hostUUIDRaw: values["host_uuid"], hostNameRaw: values["host_name"],
                                 appUUIDRaw: values["app_uuid"], appIDRaw: values["app_id"], appNameRaw: values["app_name"])
        link.error = validated.error
        link.errorField = validated.errorField
        link.hostUUID = validated.hostUUID
        link.hostName = validated.hostName
        link.appUUID = validated.appUUID
        link.appID = validated.appID
        link.appName = validated.appName
        return link
    }

    static func parseFileString(_ string: String?) -> ArtLaunchLink {
        parseFileData(string?.data(using: .utf8))
    }

    // MARK: Export helpers

    private static func singleLine(_ value: String?) -> String {
        let trimmed = artTrim(value)
        if trimmed.isEmpty { return "" }
        var clean = ""
        for scalar in trimmed.unicodeScalars where !CharacterSet.controlCharacters.contains(scalar) {
            clean.unicodeScalars.append(scalar)
        }
        return clean
    }

    static func artFileString(hostUUID: String?, hostName: String?, appUUID: String?, appName: String?, appID: String?) -> String {
        var out = "# Artemis app entry\n"
        let hUUID = singleLine(hostUUID)
        let hName = singleLine(hostName)
        let aUUID = singleLine(appUUID)
        let aName = singleLine(appName)
        let aID = singleLine(appID)
        if !hUUID.isEmpty { out += "[host_uuid] \(hUUID)\n" }
        if !hName.isEmpty { out += "[host_name] \(hName)\n" }
        if !aUUID.isEmpty { out += "[app_uuid] \(aUUID)\n" }
        if !aName.isEmpty { out += "[app_name] \(aName)\n" }
        if !aID.isEmpty { out += "[app_id] \(aID)\n" }
        return out
    }

    static func launchURLString(hostUUID: String?, hostName: String?, appUUID: String?, appName: String?, appID: String?) -> String {
        var comps = URLComponents()
        comps.scheme = "art"
        comps.host = "launch"
        var items: [URLQueryItem] = []
        if let v = hostUUID, !v.isEmpty { items.append(URLQueryItem(name: "host_uuid", value: v)) }
        if let v = hostName, !v.isEmpty { items.append(URLQueryItem(name: "host_name", value: v)) }
        if let v = appUUID, !v.isEmpty { items.append(URLQueryItem(name: "app_uuid", value: v)) }
        if let v = appName, !v.isEmpty { items.append(URLQueryItem(name: "app_name", value: v)) }
        if let v = appID, !v.isEmpty { items.append(URLQueryItem(name: "app_id", value: v)) }
        comps.queryItems = items
        return comps.string ?? ""
    }

    static func artFileString(for host: Host, app: RemoteApp) -> String {
        let hostUUID = nonEmpty(host.legacyUniqueID) ?? nonEmpty(host.serverID) ?? ""
        let hostName = host.displayName
        return artFileString(hostUUID: hostUUID, hostName: hostName, appUUID: app.uuid ?? "", appName: app.name, appID: app.appID)
    }

    static func launchURLString(for host: Host, app: RemoteApp) -> String {
        let hostUUID = nonEmpty(host.legacyUniqueID) ?? nonEmpty(host.serverID) ?? ""
        return launchURLString(hostUUID: hostUUID, hostName: host.displayName, appUUID: app.uuid ?? "", appName: app.name, appID: app.appID)
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }
}

// MARK: - Apollo OTP

enum ApolloOTP {
    /// `otpauth = UPPER(SHA256(pin + salt + passphrase))` — same as Apollo's pairing OTP scheme.
    static func authHash(pin: String, salt: String, passphrase: String) -> String? {
        guard !pin.isEmpty, !salt.isEmpty, !passphrase.isEmpty else { return nil }
        let input = pin + salt + passphrase
        let digest = SHA256.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02X", $0) }.joined()
    }

    static func isExpired(otp: String?, expiry: Date?, now: Date = Date()) -> Bool {
        guard let otp = otp, !otp.isEmpty, let expiry = expiry else { return false }
        return now.timeIntervalSince(expiry) >= 0
    }
}

// MARK: - Server info

struct ServerInfo: Equatable {
    var hostname: String?
    var uniqueID: String?
    var localIP: String?
    var state: String?
    var pairStatus: Int?
    var currentGame: String?
    var currentGameUUID: String?
    var serverCodecModeSupport: Int?
    var appVersion: String?
    var gfeVersion: String?
    var httpsPort: Int?
    var permissionKnown: Bool = false
    var permissionMask: UInt32 = 0
    var virtualDisplayCapable: Bool = false
    var virtualDisplayReady: Bool = false
    var serverCommands: [String] = []
    var macAddress: String?
    var osVersion: String?
    var rawXML: String = ""

    var isBusy: Bool { (state ?? "").hasSuffix("_SERVER_BUSY") }
    var isPaired: Bool { pairStatus == 1 }
    var isNvidiaServer: Bool { (state ?? "").contains("MJOLNIR") }

    /// Fail-closed: Apollo Server Commands only when `<Permission>` is present and grants `server_cmd`.
    var permittedServerCommands: [String] {
        guard permissionKnown, (permissionMask & ApolloPermissions.serverCommand.rawValue) != 0 else { return [] }
        return serverCommands
    }

    static func parse(_ data: Data) -> ServerInfo? {
        let parser = ServerInfoXMLParser()
        return parser.parse(data)
    }
}

private func xmlBool(_ raw: String?) -> Bool {
    guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return false }
    return value == "true" || value == "1" || value == "yes"
}

private func xmlUInt32(_ raw: String?) -> UInt32? {
    guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
    return UInt32(value)
}

private final class ServerInfoXMLParser: NSObject, XMLParserDelegate {
    private var fields: [String: String] = [:]
    private var commands: [String] = []
    private var currentElement: String?
    private var buffer = ""
    private var depth = 0

    func parse(_ data: Data) -> ServerInfo? {
        // Some hosts (GFE) declare UTF-16 while sending UTF-8 bytes.
        var payload = data
        if let text = String(data: data, encoding: .utf8), text.range(of: "encoding=\"UTF-16\"", options: .caseInsensitive) != nil {
            payload = Data(text.replacingOccurrences(of: "UTF-16", with: "UTF-8", options: .caseInsensitive).utf8)
        }
        let parser = XMLParser(data: payload)
        parser.delegate = self
        guard parser.parse() else { return nil }
        var info = ServerInfo()
        info.hostname = fields["hostname"]?.trimmed
        info.uniqueID = fields["uniqueid"]?.trimmed
        info.localIP = fields["LocalIP"]?.trimmed
        info.state = fields["state"]?.trimmed
        if let value = fields["PairStatus"]?.trimmed, !value.isEmpty { info.pairStatus = Int(value) }
        info.currentGame = fields["currentgame"]?.trimmed
        info.currentGameUUID = fields["currentgameuuid"]?.trimmed
        if let value = fields["ServerCodecModeSupport"]?.trimmed, !value.isEmpty { info.serverCodecModeSupport = Int(value) }
        info.appVersion = fields["appversion"]?.trimmed ?? fields["GfeVersion"]?.trimmed
        info.gfeVersion = fields["GfeVersion"]?.trimmed
        info.httpsPort = Int(fields["HttpsPort"]?.trimmed ?? "")
        info.macAddress = fields["mac"]?.trimmed
        info.osVersion = fields["osversion"]?.trimmed
        if let rawPermission = fields["Permission"] {
            if let mask = xmlUInt32(rawPermission) {
                info.permissionKnown = true
                info.permissionMask = mask
            }
        }
        info.virtualDisplayCapable = xmlBool(fields["VirtualDisplayCapable"])
        info.virtualDisplayReady = info.virtualDisplayCapable && xmlBool(fields["VirtualDisplayDriverReady"])
        info.serverCommands = ServerInfoXMLParser.sanitizeCommands(commands)
        info.rawXML = String(data: payload, encoding: .utf8) ?? ""
        return info
    }

    static func sanitizeCommands(_ raw: [String]) -> [String] {
        var out: [String] = []
        for item in raw {
            if out.count >= 64 { break }
            let name = item.trimmingCharacters(in: .whitespacesAndNewlines)
            if name.isEmpty { continue }
            out.append(cap(name, 128))
        }
        return out
    }

    private static func cap(_ name: String, _ limit: Int) -> String {
        if name.count <= limit { return name }
        var out = ""
        var total = 0
        for ch in name {
            let len = String(ch).utf16.count
            if total + len > limit { break }
            out.append(ch)
            total += len
        }
        return out
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        depth += 1
        if depth == 2 {
            currentElement = elementName
            buffer = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if depth == 2 && currentElement != nil { buffer += string }
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        if depth == 2, currentElement != nil, let text = String(data: CDATABlock, encoding: .utf8) { buffer += text }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if depth == 2, let key = currentElement {
            if key == "ServerCommand" {
                commands.append(buffer)
            } else if fields[key] == nil {
                fields[key] = buffer
            }
            currentElement = nil
            buffer = ""
        }
        depth -= 1
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    var nonEmptyTrimmed: String? {
        let t = trimmed
        return t.isEmpty ? nil : t
    }
}

// MARK: - App list

struct AppListResult: Equatable {
    var apps: [RemoteApp] = []
    var permissionDenied: Bool = false
    var statusCode: Int?
    var statusMessage: String?

    static func parse(_ data: Data) -> AppListResult {
        let parser = AppListXMLParser()
        return parser.parse(data)
    }
}

func stripApolloInvisibleTitleChars(_ title: String) -> String {
    title.replacingOccurrences(of: "\u{200B}", with: "").replacingOccurrences(of: "\u{200C}", with: "")
}

private final class AppListXMLParser: NSObject, XMLParserDelegate {
    private var apps: [RemoteApp] = []
    private var permissionDenied = false
    private var statusCode: Int?
    private var statusMessage: String?
    private var inApp = false
    private var currentElement: String?
    private var buffer = ""
    private var depth = 0
    private var appDepth = 0
    private var appID: String?
    private var appName = ""
    private var appUUID: String?
    private var appIDX: String?
    private var hdr = false

    func parse(_ data: Data) -> AppListResult {
        let parser = XMLParser(data: data)
        parser.delegate = self
        let ok = parser.parse()
        if !ok && apps.isEmpty && statusCode == nil {
            return AppListResult(apps: [], permissionDenied: false, statusCode: nil, statusMessage: nil)
        }
        let sorted = apps.sorted { a, b in
            let ia = a.orderIndex < 0 ? Int.max : a.orderIndex
            let ib = b.orderIndex < 0 ? Int.max : b.orderIndex
            if ia != ib { return ia < ib }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
        return AppListResult(apps: sorted, permissionDenied: permissionDenied, statusCode: statusCode, statusMessage: statusMessage)
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        depth += 1
        if depth == 1 {
            if let code = attributeDict["status_code"], let value = Int(code) { statusCode = value }
            if let message = attributeDict["status_message"] { statusMessage = message }
            return
        }
        if elementName == "App" && !inApp {
            inApp = true
            appDepth = depth
            appID = nil; appName = ""; appUUID = nil; appIDX = nil; hdr = false
            return
        }
        if inApp && depth == appDepth + 1 {
            currentElement = elementName
            buffer = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inApp && depth == appDepth + 1 && currentElement != nil { buffer += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if inApp && depth == appDepth + 1, let key = currentElement {
            switch key {
            case "AppTitle": appName = buffer.trimmed
            case "ID": appID = buffer.trimmed
            case "UUID": appUUID = buffer.trimmed
            case "IDX": appIDX = buffer.trimmed
            case "IsHdrSupported": hdr = Int(buffer.trimmed) ?? 0 != 0
            default: break
            }
            currentElement = nil
            buffer = ""
        } else if inApp && depth == appDepth && elementName == "App" {
            finishApp()
            inApp = false
        }
        depth -= 1
    }

    private func finishApp() {
        let title = stripApolloInvisibleTitleChars(appName)
        let trimmedUUID = appUUID?.trimmed ?? ""
        if title == "Permission Denied" && trimmedUUID.isEmpty && appID == ApolloProtocolIDs.fakePermissionDeniedAppID {
            // Apollo returns a fake app instead of the list when the device may not list apps.
            permissionDenied = true
            return
        }
        guard let id = appID, !id.isEmpty else { return }
        var app = RemoteApp(id: "", appID: id, name: title)
        app.uuid = trimmedUUID.isEmpty ? nil : trimmedUUID
        app.orderIndex = appIDX.flatMap { Int($0.trimmed) } ?? -1
        app.hdrSupported = hdr
        app.id = app.stableID
        apps.append(app)
    }
}

// MARK: - Host info application

extension Host {
    /// `overHTTPS` tells whether the response came from the authenticated HTTPS endpoint. Hosts
    /// always report `PairStatus=0` over plain HTTP, so an HTTP answer never un-pairs a host.
    mutating func apply(serverInfo info: ServerInfo, latencyMs: Int? = nil, overHTTPS: Bool = true, now: Date = Date()) {
        if let hostname = info.hostname?.nonEmptyTrimmed {
            serverHostname = hostname
            name = hostname
        }
        if let uid = info.uniqueID?.nonEmptyTrimmed { legacyUniqueID = uid }
        if let mac = info.macAddress?.nonEmptyTrimmed { serverMac = mac }
        serverState = info.state
        // GFE 2.8+ keeps `currentgame` after a session ends; only trust it while busy.
        if info.isBusy {
            currentGame = info.currentGame?.nonEmptyTrimmed ?? "0"
            currentGameUUID = info.currentGameUUID?.nonEmptyTrimmed ?? "0"
        } else {
            currentGame = "0"
            currentGameUUID = "0"
        }
        httpsPort = (info.httpsPort ?? 0) > 0 ? (info.httpsPort ?? 47984) : 47984
        if let codec = info.serverCodecModeSupport { serverCodecModeSupport = codec }
        serverAppVersion = info.appVersion
        gfeVersion = info.gfeVersion
        if let pair = info.pairStatus {
            if pair == 1 {
                pairState = .paired
            } else if overHTTPS || pairState != .paired {
                pairState = .unpaired
            }
        } else if !overHTTPS && pairState == .paired {
            // Keep the pairing learned over HTTPS.
        } else {
            pairState = .unknown
        }
        permissionKnown = info.permissionKnown
        permissionMask = info.permissionMask
        virtualDisplayCapable = info.virtualDisplayCapable
        virtualDisplayReady = info.virtualDisplayReady
        serverCommands = info.permittedServerCommands
        online = true
        lastSeen = now
        lastRefreshed = now
        if let latency = latencyMs { self.latencyMs = latency }
    }
}

// MARK: - /launch URL builder

struct LaunchRequest: Equatable {
    var verb: String            // "launch" or "resume"
    var urlString: String
    var riKeyHex: String
    var riKey: Data
    var riKeyID: Int32
}

enum LaunchBuilder {
    static let identityUniqueID = "0123456789ABCDEF"

    static func randomRIKey() -> (Data, Int32) {
        var key = Data(count: 16)
        _ = key.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        let id = Int32.random(in: 1...Int32(Int16.max))
        return (key, id)
    }

    static func hexString(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    /// FPS value for `mode=WxHxFPS` (Apollo accepts milli-fps such as 59940).
    static func modeFPS(settings: AppSettings, appVersion: String?) -> Int {
        if settings.customRefreshRate {
            let milli = settings.refreshRateMilliHz
            return milli % 1000 == 0 ? milli / 1000 : milli
        }
        let fps = settings.fps
        if settings.fractionalRefresh && fps == 60 { return 59940 }
        if fps == 90 || fps == 100 { return fps }
        let isSunshine = (appVersion ?? "").contains(".-")
        if fps > 60 && !isSunshine { return 0 }
        return fps
    }

    /// Builds the HTTPS `/launch` or `/resume` request following Moonlight's protocol and Apollo extensions.
    static func build(verb: String,
                      scheme: String = "https",
                      address: String,
                      port: Int,
                      uniqueID: String,
                      app: RemoteApp,
                      host: Host,
                      settings: AppSettings,
                      riKey: Data,
                      riKeyID: Int32) -> LaunchRequest {
        let size = settings.resolution
        let width = Int(size.width), height = Int(size.height)
        let fps = modeFPS(settings: settings, appVersion: host.serverAppVersion)
        let useTrueUID = !host.isNvidiaServer
        let uid = useTrueUID ? uniqueID : identityUniqueID
        let keyHex = hexString(riKey)

        var url = "\(scheme)://\(address):\(port)/\(verb)?uniqueid=\(uid)&appid=\(app.appID)"
        if let uuid = app.uuid, !uuid.isEmpty {
            let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-")
            if let encoded = uuid.addingPercentEncoding(withAllowedCharacters: allowed), !encoded.isEmpty {
                url += "&appuuid=\(encoded)"
            }
        }
        let hdr = settings.hdr && !app.uuid.map { ApolloProtocolIDs.isRemoteInput(uuid: $0) }.orFalse
        url += "&mode=\(width)x\(height)x\(fps)&additionalStates=1&sops=\(settings.optimizeGameSettings ? 1 : 0)"
        url += "&rikey=\(keyHex)&rikeyid=\(riKeyID)"
        if hdr {
            url += "&hdrMode=1&clientHdrCapVersion=0&clientHdrCapSupportedFlagsInUint32=0&clientHdrCapMetaDataId=NV_STATIC_METADATA_TYPE_1&clientHdrCapDisplayData=0x0x0x0x0x0x0x0x0x0x0"
        }
        url += "&localAudioPlayMode=\(settings.playAudioOnPC ? 1 : 0)"
        let audioInfo = settings.audioMode.surroundAudioInfo
        url += "&surroundAudioInfo=\(audioInfo)&remoteControllersBitmap=0&gcmap=0&gcpersist=1"
        if host.virtualDisplayCapable {
            if settings.virtualDisplay { url += "&virtualDisplay=1" }
            if settings.scaleFactor != 100 { url += "&scaleFactor=\(settings.scaleFactor)" }
        }
        if let extra = LiGetLaunchUrlQueryParameters() {
            let params = String(cString: extra)
            if !params.isEmpty { url += params.hasPrefix("&") ? params : "&" + params }
        }
        return LaunchRequest(verb: verb, urlString: url, riKeyHex: keyHex, riKey: riKey, riKeyID: riKeyID)
    }

    /// Decide launch vs resume: busy host → resume, except Remote Input / Terminate which always launch.
    static func shouldResume(serverBusy: Bool, isRemoteInput: Bool, isTerminate: Bool) -> Bool {
        if isTerminate { return false }
        if isRemoteInput { return false }
        return serverBusy
    }
}

private extension Optional where Wrapped == Bool {
    var orFalse: Bool { self ?? false }
}

// MARK: - Stream error mapping

enum LaunchFailure: Error, Equatable {
    case terminated          // HTTP 410
    case alreadyRunning      // HTTP 400 with "already running"
    case busy
    case notPaired
    case message(String)

    var messageKeyOrText: String {
        switch self {
        case .terminated: return "App terminated on the PC."
        case .alreadyRunning: return "An app is already running on the PC."
        case .busy: return "The PC is busy with another session."
        case .notPaired: return "This PC is not paired with MoonArc yet."
        case .message(let text): return text
        }
    }

    static func map(statusCode: Int, message: String?) -> LaunchFailure {
        let msg = (message ?? "").trimmed
        let lower = msg.lowercased()
        if statusCode == 410 || lower.contains("app terminated") { return .terminated }
        if lower.contains("already running") { return .alreadyRunning }
        if lower.contains("busy") || lower.contains("in use") { return .busy }
        return .message(msg.isEmpty ? "HTTP \(statusCode)" : msg)
    }
}
