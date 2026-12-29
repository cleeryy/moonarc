//
//  ServerClient.swift
//  MoonArc for macOS
//
//  HTTPS/HTTP transport for Sunshine/Apollo: /serverinfo, /applist, /launch,
//  /resume, /cancel, /actions/clipboard. Self-signed hosts are pinned to the
//  certificate captured during pairing, and requests present our client
//  certificate (mTLS) using a transient SecIdentity built from the stored PEM.
//

import Foundation
import Security

// MARK: - Errors

enum ServerClientError: LocalizedError {
    case transport(String)
    case http(Int, String?)
    case badResponse
    case credentialsUnavailable

    var errorDescription: String? {
        switch self {
        case .transport(let message): return message
        case .http(let code, let message): return message?.nonEmptyTrimmed ?? "HTTP \(code)"
        case .badResponse: return "Invalid response from the PC"
        case .credentialsUnavailable: return "Pairing credentials are missing on this Mac"
        }
    }
}

// MARK: - Pinned TLS delegate

final class PinnedTLSDelegate: NSObject, URLSessionDelegate {
    private let pinnedCertDER: Data?
    private let identity: SecIdentity?
    private let certificates: [SecCertificate]

    init(pinnedCertDER: Data?, identity: SecIdentity? = nil, certificates: [SecCertificate] = []) {
        self.pinnedCertDER = pinnedCertDER
        self.identity = identity
        self.certificates = certificates
    }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let method = challenge.protectionSpace.authenticationMethod
        if method == NSURLAuthenticationMethodServerTrust, let trust = challenge.protectionSpace.serverTrust {
            if let der = pinnedCertDER, let cert = SecCertificateCreateWithData(kCFAllocatorDefault, der as CFData) {
                SecTrustSetAnchorCertificates(trust, [cert] as CFArray)
                SecTrustSetAnchorCertificatesOnly(trust, true)
                SecTrustSetPolicies(trust, SecPolicyCreateBasicX509())
                var cfError: CFError?
                if SecTrustEvaluateWithError(trust, &cfError) {
                    completionHandler(.useCredential, URLCredential(trust: trust))
                } else {
                    completionHandler(.cancelAuthenticationChallenge, nil)
                }
            } else {
                // No pinned certificate: enforce normal OS trust (CA-issued hosts only).
                completionHandler(.performDefaultHandling, nil)
            }
            return
        }
        if method == NSURLAuthenticationMethodClientCertificate, let identity = identity {
            let credential = URLCredential(identity: identity, certificates: certificates.isEmpty ? nil : certificates, persistence: .none)
            completionHandler(.useCredential, credential)
            return
        }
        completionHandler(.performDefaultHandling, nil)
    }
}

// MARK: - Simple XML (status_code / status_message root)

struct SimpleXML {
    var statusCode: Int?
    var statusMessage: String?
    var fields: [String: String] = [:]

    static func parse(_ data: Data) -> SimpleXML {
        let parser = SimpleXMLParser()
        return parser.parse(data)
    }
}

private final class SimpleXMLParser: NSObject, XMLParserDelegate {
    private var result = SimpleXML()
    private var depth = 0
    private var current: String?
    private var buffer = ""

    func parse(_ data: Data) -> SimpleXML {
        let parser = XMLParser(data: data)
        parser.delegate = self
        _ = parser.parse()
        return result
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        depth += 1
        if depth == 1 {
            if let code = attributeDict["status_code"], let value = Int(code) { result.statusCode = value }
            if let message = attributeDict["status_message"] { result.statusMessage = message }
        } else if depth == 2 {
            current = elementName
            buffer = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if depth == 2, current != nil { buffer += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if depth == 2, let key = current {
            if result.fields[key] == nil { result.fields[key] = buffer.trimmed }
            current = nil
            buffer = ""
        }
        depth -= 1
    }
}

// MARK: - Server client

struct ServerProbeResult {
    var info: ServerInfo
    var usedHTTPS: Bool
    var latencyMs: Int?
}

struct LaunchSuccess {
    var sessionURL: String
    var gamesession: String
    var riKey: Data
    var riKeyID: Int32
    var verb: String
    var uniqueIDUsed: String
}

enum ServerClient {
    // MARK: Low level

    static func perform(urlString: String,
                        method: String = "GET",
                        body: Data? = nil,
                        contentType: String? = nil,
                        pinDER: Data? = nil,
                        client: ClientCredential? = nil,
                        timeout: TimeInterval = 5) async throws -> (Data, HTTPURLResponse) {
        guard let url = URL(string: urlString) else { throw ServerClientError.badResponse }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout + 5
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.urlCache = nil
        let identity = client?.identity()
        let delegate = PinnedTLSDelegate(pinnedCertDER: pinDER, identity: identity?.0, certificates: identity?.1 ?? [])
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: timeout)
        request.httpMethod = method
        if let body = body {
            request.httpBody = body
            request.setValue(contentType ?? "application/octet-stream", forHTTPHeaderField: "Content-Type")
        }
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw ServerClientError.badResponse }
            return (data, http)
        } catch let error as ServerClientError {
            throw error
        } catch {
            throw ServerClientError.transport(error.localizedDescription)
        }
    }

    private static func clientCredential(for host: Host) -> ClientCredential? {
        guard host.hasStoredCert || host.pairState == .paired else { return nil }
        return CredentialStore.shared.clientCredential
    }

    private static func pinDER(for host: Host) -> Data? {
        guard let pem = CredentialStore.shared.serverCertPEM(for: host.id) else { return nil }
        return TLSMaterial.der(fromPEM: pem)
    }

    // MARK: /serverinfo

    static func fetchServerInfo(host: Host, useHTTPS: Bool, timeout: TimeInterval = 4) async throws -> (ServerInfo, Int) {
        let scheme = useHTTPS ? "https" : "http"
        let port = useHTTPS ? host.httpsPort : host.port
        let uid = CredentialStore.shared.deviceID
        let url = "\(scheme)://\(host.address):\(port)/serverinfo?uniqueid=\(uid)"
        let start = Date()
        let (data, http) = try await perform(urlString: url,
                                             pinDER: useHTTPS ? pinDER(for: host) : nil,
                                             client: useHTTPS ? clientCredential(for: host) : nil,
                                             timeout: timeout)
        guard http.statusCode == 200 else {
            throw ServerClientError.http(http.statusCode, SimpleXML.parse(data).statusMessage)
        }
        guard let info = ServerInfo.parse(data) else { throw ServerClientError.badResponse }
        let latency = max(1, Int(Date().timeIntervalSince(start) * 1000))
        return (info, latency)
    }

    /// HTTPS first for paired hosts (Apollo permissions/virtual display are HTTPS-only),
    /// then plain HTTP.
    static func probe(host: Host, timeout: TimeInterval = 4) async -> ServerProbeResult? {
        if host.pairState == .paired, CredentialStore.shared.serverCertPEM(for: host.id) != nil {
            if let (info, latency) = try? await fetchServerInfo(host: host, useHTTPS: true, timeout: timeout) {
                return ServerProbeResult(info: info, usedHTTPS: true, latencyMs: latency)
            }
            // Some hosts only expose /serverinfo over plain HTTP even when paired.
        }
        if let (info, latency) = try? await fetchServerInfo(host: host, useHTTPS: false, timeout: timeout) {
            return ServerProbeResult(info: info, usedHTTPS: false, latencyMs: latency)
        }
        return nil
    }

    // MARK: /applist

    static func fetchAppList(host: Host, timeout: TimeInterval = 6) async throws -> AppListResult {
        let uid = CredentialStore.shared.deviceID
        let httpURL = "http://\(host.address):\(host.port)/applist?uniqueid=\(uid)"
        do {
            let (data, http) = try await perform(urlString: httpURL, timeout: timeout)
            if http.statusCode == 200 {
                return AppListResult.parse(data)
            }
            // HTTPS fallback below for non-200.
        } catch {
            // fall through to HTTPS
        }
        guard host.pairState == .paired else { throw ServerClientError.transport("The PC did not answer /applist") }
        let httpsURL = "https://\(host.address):\(host.httpsPort)/applist?uniqueid=\(uid)"
        let (data, http) = try await perform(urlString: httpsURL, pinDER: pinDER(for: host), client: clientCredential(for: host), timeout: timeout)
        guard http.statusCode == 200 else {
            throw ServerClientError.http(http.statusCode, SimpleXML.parse(data).statusMessage)
        }
        return AppListResult.parse(data)
    }

    // MARK: /launch & /resume

    static func launch(host: Host, app: RemoteApp, settings: AppSettings) async -> Result<LaunchSuccess, LaunchFailure> {
        guard host.pairState == .paired, let client = CredentialStore.shared.clientCredential, let pin = pinDER(for: host) else {
            return .failure(.notPaired)
        }
        let (riKey, riKeyID) = LaunchBuilder.randomRIKey()
        let verb = LaunchBuilder.shouldResume(serverBusy: host.isBusy, isRemoteInput: app.isRemoteInput, isTerminate: app.isTerminate) ? "resume" : "launch"
        let uid = CredentialStore.shared.deviceID
        let request = LaunchBuilder.build(verb: verb, scheme: "https", address: host.address, port: host.httpsPort,
                                          uniqueID: uid, app: app, host: host, settings: settings,
                                          riKey: riKey, riKeyID: riKeyID)
        do {
            // Launching an app can take a while on the host: allow up to 60 s.
            let (data, http) = try await perform(urlString: request.urlString, pinDER: pin, client: client, timeout: 60)
            let xml = SimpleXML.parse(data)
            let statusMessage = xml.statusMessage ?? String(data: data, encoding: .utf8)
            if http.statusCode != 200 {
                return .failure(LaunchFailure.map(statusCode: http.statusCode, message: statusMessage))
            }
            if let code = xml.statusCode, code != 200, code != 0 {
                return .failure(LaunchFailure.map(statusCode: code, message: statusMessage))
            }
            let gameSession = xml.fields["gamesession"] ?? ""
            let sessionURL = xml.fields["sessionUrl0"] ?? ""
            if (gameSession.isEmpty || gameSession == "0") && sessionURL.isEmpty {
                return .failure(.message(statusMessage?.nonEmptyTrimmed ?? "The PC refused to launch this app"))
            }
            if verb == "resume" && (gameSession.isEmpty || gameSession == "0") {
                // `resume` reports `<resume>1</resume>` instead of `<gamesession>`.
                let resumed = xml.fields["resume"] ?? ""
                if resumed.isEmpty || resumed == "0" {
                    return .failure(.message(statusMessage?.nonEmptyTrimmed ?? "The PC could not resume the app"))
                }
            }
            let usedUID = LaunchBuilder.build(verb: verb, scheme: "https", address: host.address, port: host.httpsPort,
                                              uniqueID: uid, app: app, host: host, settings: settings,
                                              riKey: riKey, riKeyID: riKeyID)
            let effectiveUID = usedUID.urlString.contains("uniqueid=\(LaunchBuilder.identityUniqueID)") ? LaunchBuilder.identityUniqueID : uid
            return .success(LaunchSuccess(sessionURL: sessionURL, gamesession: gameSession, riKey: riKey, riKeyID: riKeyID, verb: verb, uniqueIDUsed: effectiveUID))
        } catch {
            return .failure(.message((error as? ServerClientError)?.errorDescription ?? error.localizedDescription))
        }
    }

    static func cancelSession(host: Host) async {
        guard let pin = pinDER(for: host), let client = CredentialStore.shared.clientCredential else { return }
        let uid = CredentialStore.shared.deviceID
        let url = "https://\(host.address):\(host.httpsPort)/cancel?uniqueid=\(uid)"
        _ = try? await perform(urlString: url, pinDER: pin, client: client, timeout: 4)
    }

    // MARK: Clipboard (/actions/clipboard)

    static func clipboardQuery() -> String {
        let uid = CredentialStore.shared.deviceID
        return "type=text&devicename=MoonArc&uniqueid=\(uid)"
    }

    static func sendClipboard(host: Host, text: String) async throws {
        guard let pin = pinDER(for: host), let client = clientCredential(for: host) else { throw ServerClientError.credentialsUnavailable }
        let url = "https://\(host.address):\(host.httpsPort)/actions/clipboard?\(clipboardQuery())"
        let (data, http) = try await perform(urlString: url, method: "POST", body: Data(text.utf8), contentType: "text/plain", pinDER: pin, client: client, timeout: 5)
        guard http.statusCode == 200 else {
            throw ServerClientError.http(http.statusCode, SimpleXML.parse(data).statusMessage ?? "Clipboard denied by the PC")
        }
    }

    static func fetchClipboard(host: Host) async throws -> String {
        guard let pin = pinDER(for: host), let client = clientCredential(for: host) else { throw ServerClientError.credentialsUnavailable }
        let url = "https://\(host.address):\(host.httpsPort)/actions/clipboard?\(clipboardQuery())"
        let (data, http) = try await perform(urlString: url, pinDER: pin, client: client, timeout: 5)
        guard http.statusCode == 200 else {
            throw ServerClientError.http(http.statusCode, SimpleXML.parse(data).statusMessage ?? "Clipboard denied by the PC")
        }
        return String(data: data, encoding: .utf8) ?? ""
    }
}

// MARK: - Pairing transport

enum PairingTransport {
    struct Response {
        var data: Data
        var statusCode: Int
        var pinnedCertPEM: String?
        var pinnedCertDER: Data?
    }

    /// Runs one pairing request produced by the m-c pairing state machine.
    /// `unverifiedCertPem` pins the self-signed server cert for this single request;
    /// a nil pin on HTTPS means the host uses a CA-issued certificate (normal OS trust).
    static func send(address: String,
                     httpPort: Int,
                     httpsPort: Int,
                     request: HTTP_REQUEST_DATA,
                     client: ClientCredential,
                     pinnedCertPEM: String? = nil,
                     pin: String? = nil,
                     passphrase: String? = nil) async throws -> Response {
        let path = request.path.map { String(cString: $0) } ?? "/"
        let query = request.query.map { String(cString: $0) } ?? ""
        var finalQuery = query
        let useHTTPS = request.useHttps

        let pinPEM: String? = useHTTPS
            ? (request.unverifiedCertPem.map { String(cString: $0) } ?? pinnedCertPEM)
            : nil
        let pinDER: Data? = pinPEM.flatMap { TLSMaterial.der(fromPEM: $0) }

        let method = request.postBody != nil ? "POST" : "GET"
        let body: Data? = {
            guard let ptr = request.postBody, request.postBodyLength > 0 else { return nil }
            return Data(bytes: ptr, count: request.postBodyLength)
        }()
        let contentType = request.contentType.map { String(cString: $0) } ?? "application/octet-stream"
        let timeoutMs = request.timeoutMs
        let timeout: TimeInterval = timeoutMs == 0 ? 300 : max(10, Double(timeoutMs) / 1000.0 + 5)

        let scheme = useHTTPS ? "https" : "http"
        let port = useHTTPS ? httpsPort : httpPort
        var urlString = "\(scheme)://\(address):\(port)\(path)"
        if !finalQuery.isEmpty { urlString += "?\(finalQuery)" }

        // Apollo OTP pairing: add `otpauth` to the getservercert request.
        if useHTTPS && path == "/pair" && finalQuery.contains("phrase=getservercert") {
            var saltHex: String?
            for pair in finalQuery.components(separatedBy: "&") where pair.hasPrefix("salt=") {
                saltHex = String(pair.dropFirst("salt=".count))
            }
            if let salt = saltHex, let pin = pin, let phrase = passphrase,
               let hash = ApolloOTP.authHash(pin: pin, salt: salt, passphrase: phrase) {
                finalQuery += "&otpauth=\(hash)"
                urlString = "\(scheme)://\(address):\(port)\(path)?\(finalQuery)"
            }
        }

        let (data, http) = try await ServerClient.perform(urlString: urlString, method: method, body: body,
                                                          contentType: contentType, pinDER: pinDER,
                                                          client: client, timeout: timeout)
        return Response(data: data, statusCode: http.statusCode, pinnedCertPEM: pinPEM, pinnedCertDER: pinDER)
    }
}
