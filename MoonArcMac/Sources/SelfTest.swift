//
//  SelfTest.swift
//  MoonArc for macOS
//
//  Pure-logic test suite run with `--selftest` (no network, no UI).
//  Prints a PASS/FAIL report and exits with a non-zero status on failure.
//

import Foundation
import CoreGraphics

struct SelfTestCheck {
    let name: String
    let passed: Bool
    let detail: String
}

struct SelfTestReport {
    let checks: [SelfTestCheck]

    var passed: Bool { checks.allSatisfy { $0.passed } }
    var failedCount: Int { checks.filter { !$0.passed }.count }

    func textReport() -> String {
        var lines: [String] = []
        lines.append("MoonArcMac self-test")
        lines.append("=====================")
        for check in checks {
            let mark = check.passed ? "PASS" : "FAIL"
            lines.append("[\(mark)] \(check.name)\(check.detail.isEmpty ? "" : " — \(check.detail)")")
        }
        lines.append("---------------------")
        lines.append("\(checks.count) checks, \(checks.count - failedCount) passed, \(failedCount) failed")
        lines.append(passed ? "SELFTEST: OK" : "SELFTEST: FAILED")
        return lines.joined(separator: "\n") + "\n"
    }
}

enum SelfTest {
    private static func check(_ name: String, _ condition: Bool, _ detail: @autoclosure () -> String = "") -> SelfTestCheck {
        SelfTestCheck(name: name, passed: condition, detail: detail())
    }

    static func runAll() -> SelfTestReport {
        var checks: [SelfTestCheck] = []

        // MARK: Theme tokens & contrast
        do {
            var tokenCountOK = true
            var contrastOK = true
            var worst = 999.0
            var worstLabel = ""
            for dark in [false, true] {
                for high in [false, true] {
                    let tokens = ThemeTables.tokens(isDark: dark, highContrast: high)
                    if tokens.count != ThemeToken.allCases.count { tokenCountOK = false; continue }
                    let bg = tokens[ThemeToken.windowBackground.rawValue]
                    let card = tokens[ThemeToken.cardBackground.rawValue]
                    let label = tokens[ThemeToken.label.rawValue]
                    let secondary = tokens[ThemeToken.secondaryLabel.rawValue]
                    let accent = tokens[ThemeToken.accent.rawValue]
                    let accentFill = tokens[ThemeToken.accentFill.rawValue]
                    let onAccent = tokens[ThemeToken.onAccent.rawValue]
                    let pairs: [(String, Double, Double)] = [
                        ("label/window", label.contrast(with: bg), 7.0),
                        ("secondary/window", secondary.contrast(with: bg), 4.5),
                        ("accent/window", accent.contrast(with: bg), 4.5),
                        ("accent/card", accent.contrast(with: card), 4.5),
                        ("label/card", label.contrast(with: card), 7.0),
                        ("onAccent/accentFill", onAccent.contrast(with: accentFill), 4.5)
                    ]
                    for (name, ratio, threshold) in pairs {
                        if ratio < threshold {
                            contrastOK = false
                            worstLabel = "dark=\(dark)/hc=\(high) \(name)=\(String(format: "%.2f", ratio))"
                        } else if ratio < worst {
                            worst = ratio
                            worstLabel = "dark=\(dark)/hc=\(high) \(name)"
                        }
                    }
                }
            }
            checks.append(check("theme.tokenCount", tokenCountOK, "\(ThemeToken.allCases.count) tokens × light/dark × normal/HC"))
            checks.append(check("theme.contrastAA", contrastOK, contrastOK ? "lowest \(String(format: "%.2f", worst)) (\(worstLabel))" : "failed: \(worstLabel)"))
            let light = MoonTheme(isDark: false)
            let dark = MoonTheme(isDark: true)
            let defaults = AppSettings()
            checks.append(check("theme.lightDarkSwitch", light.windowBackground != dark.windowBackground && light.label != dark.label && light.accent != dark.accent))
            checks.append(check("theme.typographyDefault", defaults.typography == .rounded && TypographyKind.rounded.design == .rounded && TypographyKind.serif.design == .serif && TypographyKind.classic.design == .default))
        }

        // MARK: art:// pairing links
        do {
            let link = ArtPairLink.parse("art://192.168.1.20:47989?pin=1234&passphrase=Abcd1234&name=Salon%20PC")
            checks.append(check("artLink.pairBasic", link.isValid && link.host == "192.168.1.20" && link.port == 47989 && link.otp == "1234" && link.passphrase == "Abcd1234" && link.name == "Salon PC", "host=\(link.host ?? "nil") port=\(link.port)"))
            checks.append(check("artLink.displayHost", link.displayHost == "192.168.1.20:47989"))

            let pairAuthority = ArtPairLink.parse("art://pair?host=mon-pc.local&otp=123456&exp=2000000000")
            checks.append(check("artLink.pairAuthority", pairAuthority.isValid && pairAuthority.host == "mon-pc.local" && pairAuthority.port == 47989 && pairAuthority.displayOTP == "123 456", "error=\(pairAuthority.error?.rawValue ?? "none")"))
            checks.append(check("artLink.otpExpiry", pairAuthority.error(at: Date(timeIntervalSince1970: 1_999_999_999)) == nil && pairAuthority.error(at: Date(timeIntervalSince1970: 2_000_000_000)) == .otpExpired))

            let fp = String(repeating: "ab", count: 32)
            let withCert = ArtPairLink.parse("art://10.0.0.5?cert=\(fp.prefix(2)):\(fp.dropFirst(2))")
            checks.append(check("artLink.fingerprint", withCert.isValid && withCert.fingerprint == fp))

            let cases: [(String, ArtLinkError?)] = [
                ("", .empty),
                ("https://192.168.1.20", .wrongScheme),
                ("art://bad host", .malformed),
                ("art://host:abc?pin=1234", .invalidPort),
                ("art://host:70000?pin=1234", .invalidPort),
                ("art://host?pin=12", .invalidOTP),
                ("art://host?pin=123456789", .invalidOTP),
                ("art://host?passphrase=ab", .invalidPassphrase),
                ("art://host?passphrase=bad-passphrase", .invalidPassphrase),
                ("art://host?foo=1", .unknownField),
                ("art://host?pin=1234&pin=1234", .duplicateField),
                ("art://user@host?pin=1234", .unsafeComponents),
                ("art://host?name=Bad%0AAll&pin=1234", .unsafeComponents),
                ("art://host?exp=2000000000", .invalidExpiry),
                ("art://host?exp=12&pin=1234", .invalidExpiry),
                ("art://", .missingHost),
                ("art://999.1.1.1?pin=1234", .invalidHost),
                ("art://host%20name?pin=1234", .invalidHost)
            ]
            var allMatch = true
            var firstBad = ""
            for (raw, expected) in cases {
                let parsed = ArtPairLink.parse(raw)
                if parsed.error != expected {
                    allMatch = false
                    firstBad = "\(raw) → \(parsed.error?.rawValue ?? "nil") (expected \(expected?.rawValue ?? "nil"))"
                    break
                }
            }
            checks.append(check("artLink.rejections", allMatch, allMatch ? "\(cases.count) invalid links rejected" : firstBad))
            checks.append(check("artLink.hostValidation", isValidPairHost("192.168.1.20") && isValidPairHost("my-pc.local") && !isValidPairHost("10.0.0") && !isValidPairHost("-bad.local") && !isValidPairHost("host.123") && !isValidPairHost("01.2.3.4")))
            checks.append(check("artLink.uuidNormalize", normalizedUUID("8cb5c136da674f99b4a1f9cd35005cf4") == "8cb5c136-da67-4f99-b4a1-f9cd35005cf4" && normalizedUUID("nope") == nil))
        }

        // MARK: art://launch & .art files
        do {
            let hostUUID = "a1b2c3d4e5f60718"
            let appUUID = "7e1f6d0a-1c2b-4f3e-9a8b-111111111111"
            let url = ArtLaunchLink.launchURLString(hostUUID: hostUUID, hostName: "Studio PC", appUUID: appUUID, appName: "Cyberpunk 2077", appID: "0")
            let parsedURL = ArtLaunchLink.parseURLString(url)
            checks.append(check("artLaunch.roundTripURL", parsedURL.isValid && parsedURL.hostUUID == hostUUID && parsedURL.hostName == "Studio PC" && parsedURL.appUUID == appUUID && parsedURL.appID == "0", url))

            let art = ArtLaunchLink.artFileString(hostUUID: hostUUID, hostName: "Studio PC", appUUID: appUUID, appName: "Cyberpunk 2077", appID: "0")
            let parsedFile = ArtLaunchLink.parseFileData(Data(art.utf8))
            checks.append(check("artLaunch.roundTripFile", parsedFile.isValid && parsedFile.fromFile && parsedFile.hostUUID == hostUUID && parsedFile.appUUID == appUUID && parsedFile.appName == "Cyberpunk 2077" && parsedFile.appID == "0"))

            let bomFile = "\u{FEFF}# comment\n[host_uuid] ABC12345\n[host_name] My PC\n[app_id] 42\n\n[app_name] Steam\n"
            let parsedBOM = ArtLaunchLink.parseFileString(bomFile)
            checks.append(check("artLaunch.bomAndComments", parsedBOM.isValid && parsedBOM.hostName == "My PC" && parsedBOM.appID == "42" && parsedBOM.appName == "Steam"))

            let invalid: [(String, ArtLaunchError)] = [
                ("art://launch?host_uuid=zzzzzzzz&app_id=12", .invalidUUID),
                ("art://launch?host_uuid=abc12345", .missingApp),
                ("art://launch?host_uuid=abc12345&app_id=abc", .invalidAppID),
                ("art://launch?host_uuid=abc12345&app_id=12&extra=1", .unknownField),
                ("art://launch?host_uuid=abc12345&host_uuid=abc12345&app_id=12", .duplicateField),
                ("art://launch:80?host_uuid=abc12345&app_id=12", .unsafeComponents),
                ("art://other?host_uuid=abc12345&app_id=12", .invalidAction),
                ("art://launch?app_id=12", .missingHost),
                ("art://launch?host_uuid=abc12345&app_name=Bad%0AName&app_id=12", .unsafeComponents)
            ]
            var bad = ""
            var ok = true
            for (raw, expected) in invalid {
                let result = ArtLaunchLink.parseURLString(raw)
                if result.error != expected { ok = false; bad = "\(raw) → \(result.error?.rawValue ?? "nil") (expected \(expected.rawValue))"; break }
            }
            checks.append(check("artLaunch.rejections", ok, ok ? "\(invalid.count) invalid launch links rejected" : bad))
            checks.append(check("artLaunch.fileErrors", ArtLaunchLink.parseFileData(Data()).error == .empty && ArtLaunchLink.parseFileData(Data([0x00, 0x01])).error == .binary && ArtLaunchLink.parseFileData(Data("[bogus] x".utf8)).error == .unknownField && ArtLaunchLink.parseFileData(Data(repeating: 0x41, count: 70_000)).error == .fileTooLarge))
        }

        // MARK: Apollo OTP hashing
        do {
            let hash = ApolloOTP.authHash(pin: "1234", salt: "00ff", passphrase: "Secret1")
            let expected = "AA621CD37FE905524CA750658538464D9CB31E88269A0D04AFCEEC55FE54A673"
            checks.append(check("apollo.otpHash", hash == expected, hash ?? "nil"))
            checks.append(check("apollo.otpHashInputs", ApolloOTP.authHash(pin: "", salt: "00ff", passphrase: "Secret1") == nil && ApolloOTP.authHash(pin: "1234", salt: "", passphrase: "x") == nil))
        }

        // MARK: /serverinfo parsing (Apollo)
        do {
            let xml = """
            <?xml version="1.0" encoding="utf-8"?>
            <root status_code="200" status_message="OK">
            <hostname>Studio-PC</hostname>
            <uniqueid>A1B2C3D4E5F60718</uniqueid>
            <LocalIP>192.168.1.42</LocalIP>
            <state>SUNSHINE_SERVER_BUSY</state>
            <PairStatus>1</PairStatus>
            <currentgame>Cyberpunk 2077</currentgame>
            <currentgameuuid>7E1F6D0A-1C2B-4F3E-9A8B-111111111111</currentgameuuid>
            <ServerCodecModeSupport>769</ServerCodecModeSupport>
            <appversion>Apollo 0.3.2</appversion>
            <GfeVersion>3.27.0.0</GfeVersion>
            <HttpsPort>47984</HttpsPort>
            <mac>AA:BB:CC:DD:EE:FF</mac>
            <Permission>119480064</Permission>
            <VirtualDisplayCapable>true</VirtualDisplayCapable>
            <VirtualDisplayDriverReady>1</VirtualDisplayDriverReady>
            <ServerCommand> Lock PC </ServerCommand>
            <ServerCommand>Sleep</ServerCommand>
            <ServerCommand></ServerCommand>
            <ServerCommand>Steam Big Picture</ServerCommand>
            <ServerCommand>   </ServerCommand>
            </root>
            """
            let info = ServerInfo.parse(Data(xml.utf8))
            checks.append(check("serverinfo.basic", info != nil && info?.hostname == "Studio-PC" && info?.uniqueID == "A1B2C3D4E5F60718" && info?.isBusy == true && info?.isPaired == true, info?.hostname ?? "nil"))
            checks.append(check("serverinfo.apolloFields", info?.permissionKnown == true && info?.permissionMask == ApolloPermissions.all.rawValue && info?.virtualDisplayCapable == true && info?.virtualDisplayReady == true))
            checks.append(check("serverinfo.commands", info?.permittedServerCommands == ["Lock PC", "Sleep", "Steam Big Picture"], (info?.permittedServerCommands ?? []).joined(separator: ",")))
            checks.append(check("serverinfo.currentGame", info?.currentGame == "Cyberpunk 2077" && info?.currentGameUUID?.lowercased() == "7e1f6d0a-1c2b-4f3e-9a8b-111111111111"))

            let noPermXML = "<root><hostname>Plain</hostname><state>SUNSHINE_SERVER_FREE</state><PairStatus>1</PairStatus><ServerCommand>Lock PC</ServerCommand><currentgame>Stale</currentgame><currentgameuuid>stale</currentgameuuid></root>"
            let plain = ServerInfo.parse(Data(noPermXML.utf8))
            checks.append(check("serverinfo.failClosed", plain?.permissionKnown == false && plain?.permittedServerCommands.isEmpty == true && plain?.virtualDisplayCapable == false))

            var host = Host(name: "192.168.1.42", address: "192.168.1.42")
            if let info = info { host.apply(serverInfo: info, latencyMs: 5) }
            checks.append(check("serverinfo.applyHost", host.name == "Studio-PC" && host.pairState == .paired && host.isBusy && host.legacyUniqueID == "A1B2C3D4E5F60718" && host.httpsPort == 47984 && host.latencyMs == 5 && host.serverCommands.count == 3 && host.serverCodecModeSupport == 769))
            checks.append(check("serverinfo.hostPermissions", host.canLaunch && host.canListApps && host.canSetClipboard && host.canReadClipboard && host.permittedServerCommands.count == 3 && host.virtualDisplayReady))
            if let plain = plain {
                var h2 = Host(name: "x", address: "x")
                h2.currentGame = "Old"
                h2.apply(serverInfo: plain)
                checks.append(check("serverinfo.notBusyClearsGame", h2.currentGame == "0" && h2.currentGameUUID == "0" && h2.isBusy == false && h2.pairState == .paired))
            }
        }

        // MARK: /applist parsing
        do {
            let xml = """
            <?xml version="1.0"?>
            <root status_code="200">
            <App><AppTitle>\u{200B}Cyberpunk 2077</AppTitle><ID>0</ID><UUID>7E1F6D0A-1C2B-4F3E-9A8B-111111111111</UUID><IDX>2</IDX><IsHdrSupported>1</IsHdrSupported></App>
            <App><AppTitle>Hollow Knight</AppTitle><ID>2</ID><UUID>7E1F6D0A-1C2B-4F3E-9A8B-333333333333</UUID><IDX>0</IDX><IsHdrSupported>0</IsHdrSupported></App>
            <App><AppTitle>Remote Input</AppTitle><ID>90</ID><UUID>\(ApolloProtocolIDs.remoteInputUUID)</UUID><IDX>5</IDX></App>
            <App><AppTitle>Terminate App</AppTitle><ID>91</ID><UUID>\(ApolloProtocolIDs.terminateUUID)</UUID><IDX>6</IDX></App>
            <App><AppTitle>Stardew\u{200C} Valley</AppTitle><ID>3</ID><UUID>7E1F6D0A-1C2B-4F3E-9A8B-444444444444</UUID><IDX>1</IDX><IsHdrSupported>0</IsHdrSupported></App>
            </root>
            """
            let list = AppListResult.parse(Data(xml.utf8))
            let names = list.apps.map(\.name)
            checks.append(check("applist.orderAndSanitize", names == ["Hollow Knight", "Stardew Valley", "Cyberpunk 2077", "Remote Input", "Terminate App"], names.joined(separator: " | ")))
            checks.append(check("applist.kinds", list.apps.count == 5 && list.apps[3].kind == .remoteInput && list.apps[4].kind == .terminate && list.apps[2].kind == .normal && list.apps[2].hdrSupported && !list.apps[0].hdrSupported))
            checks.append(check("applist.ids", list.apps[2].id == "7e1f6d0a-1c2b-4f3e-9a8b-111111111111" && list.apps[4].id == ApolloProtocolIDs.terminateUUID.lowercased()))

            let fake = "<root status_code=\"200\"><App><AppTitle>Permission Denied</AppTitle><ID>114514</ID><IsHdrSupported>0</IsHdrSupported><IDX>0</IDX></App></root>"
            let denied = AppListResult.parse(Data(fake.utf8))
            checks.append(check("applist.fakePermissionDenied", denied.permissionDenied && denied.apps.isEmpty))

            let host = DemoData.salonPC()
            let celeste = host.apps.first { $0.name == "Celeste" }
            checks.append(check("host.runningApp", host.isBusy && host.runningApp?.name == "Celeste" && (celeste.map { host.isRunning(app: $0) } ?? false)))
            let studio = DemoData.studioPC()
            checks.append(check("host.idleRunning", !studio.isBusy && studio.runningApp == nil && !studio.isRunning(app: studio.apps[0])))
        }

        // MARK: Launch URL builder
        do {
            var settings = AppSettings()
            settings.resolutionPreset = .p1080
            settings.fps = 60
            settings.bitrateKbps = 20000
            settings.hdr = true
            settings.virtualDisplay = true
            settings.scaleFactor = 125
            settings.audioMode = .stereo
            var host = DemoData.studioPC()
            host.serverAppVersion = "Apollo 0.3.2"
            let app = host.apps[0]
            let key = Data([0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88, 0x99, 0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF])
            let request = LaunchBuilder.build(verb: "launch", address: host.address, port: host.httpsPort, uniqueID: "AABBCCDDEEFF0011", app: app, host: host, settings: settings, riKey: key, riKeyID: 4321)
            let u = request.urlString
            checks.append(check("launch.base", u.lowercased().hasPrefix("https://192.168.1.42:47984/launch?uniqueid=aabbccddeeff0011&appid=0&appuuid=7e1f6d0a-1c2b-4f3e-9a8b-111111111111&mode=1920x1080x60"), String(u.prefix(120))))
            checks.append(check("launch.params", u.contains("rikey=00112233445566778899aabbccddeeff") && u.contains("rikeyid=4321") && u.contains("hdrMode=1") && u.contains("virtualDisplay=1") && u.contains("scaleFactor=125") && u.contains("corever=1") && u.contains("sops=1") && u.contains("surroundAudioInfo=131075") && u.contains("gcpersist=1"), String(u.suffix(160))))

            var gfeHost = host
            gfeHost.serverState = "MJOLNIR_SERVER_FREE"
            let gfeRequest = LaunchBuilder.build(verb: "resume", scheme: "https", address: "10.0.0.9", port: 47984, uniqueID: "AABBCCDDEEFF0011", app: app, host: gfeHost, settings: settings, riKey: key, riKeyID: 7)
            checks.append(check("launch.gfeIdentity", gfeRequest.urlString.contains("uniqueid=0123456789ABCDEF") && gfeRequest.urlString.contains("/resume?"), String(gfeRequest.urlString.prefix(70))))

            var fpsSettings = settings
            fpsSettings.fractionalRefresh = true
            fpsSettings.fps = 60
            checks.append(check("launch.fps59940", LaunchBuilder.modeFPS(settings: fpsSettings, appVersion: "Apollo 0.3.2") == 59940))
            fpsSettings.fractionalRefresh = false
            fpsSettings.fps = 90
            checks.append(check("launch.fps90", LaunchBuilder.modeFPS(settings: fpsSettings, appVersion: "Apollo 0.3.2") == 90))
            fpsSettings.fps = 144
            checks.append(check("launch.fps144", LaunchBuilder.modeFPS(settings: fpsSettings, appVersion: "7.1.431.-1") == 144 && LaunchBuilder.modeFPS(settings: fpsSettings, appVersion: "Apollo 0.3.2") == 0))
            fpsSettings.customRefreshRate = true
            fpsSettings.refreshRateMilliHz = 119880
            checks.append(check("launch.customRefresh", LaunchBuilder.modeFPS(settings: fpsSettings, appVersion: "Apollo 0.3.2") == 119880 && LaunchBuilder.modeFPS(settings: { var s = fpsSettings; s.refreshRateMilliHz = 144000; return s }(), appVersion: "Apollo 0.3.2") == 144))

            checks.append(check("launch.resumeDecision", LaunchBuilder.shouldResume(serverBusy: true, isRemoteInput: false, isTerminate: false) && !LaunchBuilder.shouldResume(serverBusy: true, isRemoteInput: true, isTerminate: false) && !LaunchBuilder.shouldResume(serverBusy: true, isRemoteInput: false, isTerminate: true) && !LaunchBuilder.shouldResume(serverBusy: false, isRemoteInput: false, isTerminate: false)))
            checks.append(check("launch.failureMap", LaunchFailure.map(statusCode: 410, message: nil) == .terminated && LaunchFailure.map(statusCode: 400, message: "App already running") == .alreadyRunning && LaunchFailure.map(statusCode: 503, message: "Server is busy") == .busy && LaunchFailure.map(statusCode: 403, message: "Nope") == .message("Nope")))
        }

        // MARK: Crypto bridge, keypair, TLS identity, server ID
        do {
            let cred = CredentialStore.shared.ensureClientCredential()
            checks.append(check("crypto.clientKeypair", cred != nil && cred!.certPEM.contains("BEGIN CERTIFICATE") && cred!.keyPEM.contains("PRIVATE KEY"), cred == nil ? "nil" : "\(cred!.certPEM.count) + \(cred!.keyPEM.count) chars"))
            if let cred = cred {
                let der = TLSMaterial.der(fromPEM: cred.certPEM)
                checks.append(check("crypto.pemToDER", der != nil && (der?.count ?? 0) > 400, "\(der?.count ?? 0) bytes"))
                let identity = TLSMaterial.identity(certPEM: cred.certPEM, keyPEM: cred.keyPEM)
                checks.append(check("crypto.pkcs12Identity", identity != nil, identity == nil ? "SecPKCS12Import failed" : "SecIdentity ready"))
                let sid = CredentialStore.shared.computeServerID(certPEM: cred.certPEM)
                checks.append(check("crypto.serverID", sid?.hasPrefix("spki-") == true && (sid?.count ?? 0) > 60, sid ?? "nil"))
                checks.append(check("crypto.persistedFiles", CredentialStore.shared.clientCredential != nil && CredentialStore.shared.deviceID.count == 16, CredentialStore.shared.deviceID))
            }
        }

        // MARK: Persistence & merge
        do {
            let dir = AppPaths.baseDirectory
            let hostsURL = dir.appendingPathComponent("selftest_hosts.json")
            let sample = DemoData.hosts()
            let saved = JSONStore.save(sample, to: hostsURL)
            let loaded = JSONStore.load([Host].self, from: hostsURL)
            checks.append(check("store.hostsRoundTrip", saved && loaded?.count == 4 && loaded?.first?.displayName == "Studio PC" && loaded?.first?.apps.count == 11 && loaded?.first?.serverCommands.count == 4))

            var settings = AppSettings()
            settings.typography = .serif
            settings.appearance = .dark
            settings.highContrast = true
            settings.language = .fr
            settings.fps = 120
            settings.bitrateKbps = 45000
            settings.resolutionPreset = .p1440
            settings.hdr = true
            let setURL = dir.appendingPathComponent("selftest_settings.json")
            let savedSettings = JSONStore.save(settings, to: setURL)
            let loadedSettings = JSONStore.load(AppSettings.self, from: setURL)
            checks.append(check("store.settingsRoundTrip", savedSettings && loadedSettings == settings))

            var existing = [RemoteApp(id: "x", appID: "0", name: "Game")]
            existing[0].pinned = true
            existing[0].hidden = true
            existing[0].lastPlayed = Date(timeIntervalSince1970: 1_700_000_000)
            var incoming = RemoteApp(id: "x", appID: "0", name: "Game Renamed")
            incoming.id = "x"
            let merged = AppModel.mergeApps(existing: existing, incoming: [incoming])
            checks.append(check("store.mergeApps", merged.first?.pinned == true && merged.first?.hidden == true && merged.first?.name == "Game Renamed" && merged.first?.lastPlayed == Date(timeIntervalSince1970: 1_700_000_000)))
            let sanitized = AppModel.sanitizeAddress("http://192.168.1.42:47989/serverinfo")
            checks.append(check("store.sanitizeAddress", sanitized == "192.168.1.42" && AppModel.sanitizeAddress("bad host") == nil && AppModel.sanitizeAddress("my-pc.local") == "my-pc.local"))
        }

        // MARK: Video helpers, input map, WoL, demo data
        do {
            let annexB: [UInt8] = [0, 0, 0, 1, 0x67, 0xAA, 0xBB, 0, 0, 0, 1, 0x68, 0x11]
            let avcc = VideoRenderer.avcc(from: Data(annexB)) ?? []
            let expected: [UInt8] = [0, 0, 0, 4, 0x67, 0xAA, 0xBB, 0x00, 0, 0, 0, 2, 0x68, 0x11]
            checks.append(check("video.annexBToAVCC", avcc == expected, "\(avcc.count) bytes: \(avcc.map { String(format: "%02x", $0) }.joined())"))
            checks.append(check("video.avccRejectsGarbage", VideoRenderer.avcc(from: Data([1, 2, 3])) == nil))

            checks.append(check("input.keyMap", KeyMap.vk(for: 0x00) == 0x41 && KeyMap.vk(for: 0x0D) == 0x57 && KeyMap.vk(for: 0x31) == 0x20 && KeyMap.vk(for: 0x35) == 0x1B && KeyMap.vk(for: 0x24) == 0x0D && KeyMap.vk(for: 0x7B) == 0x25 && KeyMap.vk(for: 0x7E) == 0x26))
            checks.append(check("input.modifiers", KeyMap.modifiers([.shift, .command]) == 0x09 && KeyMap.modifiers([.control, .option]) == 0x06 && KeyMap.modifier(keyCode: 55, flags: [.command])?.down == true && KeyMap.modifier(keyCode: 56, flags: [])?.down == false))

            let mac = WakeOnLAN.parseMAC("AA:BB:CC:DD:EE:FF")
            let magic = mac.map { WakeOnLAN.magicPacket(macBytes: $0) } ?? Data()
            checks.append(check("wol.magicPacket", mac != nil && magic.count == 102 && magic.prefix(6).allSatisfy { $0 == 0xFF } && magic.suffix(6) == Data([0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF]) && WakeOnLAN.parseMAC("nope") == nil))

            let demo = DemoData.hosts()
            checks.append(check("demo.hosts", demo.count == 4 && demo[0].isDefault && demo[0].favorite && demo[0].permissionKnown && demo[0].virtualDisplayReady && demo[0].visibleApps.count == 11 && demo[0].visibleApps.first?.pinned == true))
            checks.append(check("demo.salon", demo[1].isBusy && demo[1].runningApp?.name == "Celeste" && demo[1].apps.first(where: { $0.name == "Celeste" })?.pinned == true && demo[3].pairState == .unpaired))

            let themes = StreamPreset.all
            var presetSettings = AppSettings()
            if let preset = themes.first(where: { $0.id == "4khdr" }) {
                presetSettings.apply(preset)
            }
            checks.append(check("demo.presets", themes.count == 5 && presetSettings.resolution == CGSize(width: 3840, height: 2160) && presetSettings.bitrateKbps == 80000 && presetSettings.hdr && presetSettings.codec == .hevc && presetSettings.preferredPresetID == "4khdr"))
        }

        // MARK: Localization completeness (EN / FR key parity + sample strings)
        do {
            let enKeys = Set(Strings.en.keys)
            let frKeys = Set(Strings.fr.keys)
            checks.append(check("l10n.keyParity", enKeys == frKeys, "en=\(enKeys.count) fr=\(frKeys.count) missingFR=\(enKeys.subtracting(frKeys).sorted().prefix(3).joined(separator: ","))"))
            // Reversed literals so the source itself stays clean of the terms it rejects.
            let banned = ["yzoc", "etuc", "etteuqoc", "letsap", "redneval", "tnim", "hcaep", "traeh", "elkraps", "evol", "emorhonam"].map { String($0.reversed()) }
            var violations: [String] = []
            for (key, value) in Strings.en {
                let haystack = (key + " " + value).lowercased()
                for word in banned where haystack.contains(word) { violations.append("en:\(key):\(word)") }
            }
            for (key, value) in Strings.fr {
                let haystack = (key + " " + value).lowercased()
                for word in banned where haystack.contains(word) { violations.append("fr:\(key):\(word)") }
            }
            checks.append(check("l10n.noBannedTerms", violations.isEmpty, violations.isEmpty ? "scanned \(Strings.en.count + Strings.fr.count) strings" : violations.prefix(3).joined(separator: ", ")))
            let fr = Strings(language: .fr)
            let en = Strings(language: .en)
            checks.append(check("l10n.samples", en.t("hosts.add") == "Add PC" && fr.t("hosts.add") == "Ajouter un PC" && fr.f("hosts.appCount", 3) == "3 apps" && en.t("missing.key") == "missing.key"))
        }

        return SelfTestReport(checks: checks)
    }
}
