//
//  AppModel.swift
//  MoonArc for macOS
//
//  Single source of truth for hosts, settings, pairing, discovery, refresh
//  loops and stream session hand-off.
//

import Foundation
import SwiftUI
import AppKit
import UniformTypeIdentifiers

enum SidebarSection: String, CaseIterable, Identifiable {
    case hosts, favorites, recents
    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .hosts: return "sidebar.hosts"
        case .favorites: return "sidebar.favorites"
        case .recents: return "sidebar.recents"
        }
    }

    var symbol: String {
        switch self {
        case .hosts: return "desktopcomputer"
        case .favorites: return "star.fill"
        case .recents: return "clock.arrow.circlepath"
        }
    }
}

struct Toast: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var symbol: String = "info.circle.fill"
}

struct StreamRequest: Identifiable, Hashable {
    let id = UUID()
    var hostID: UUID?
    var appID: String?
    var demo: Bool
    var hostName: String
    var appName: String
    var appUUID: String? = nil
    var isRemoteInput: Bool = false
    var isTerminate: Bool = false
}

enum PairingStatus: Equatable {
    case running, success, failed, cancelled
}

struct PairingFlow: Identifiable, Equatable {
    let id = UUID()
    var hostID: UUID
    var hostName: String
    var pin: String
    var passphrase: String?
    var phase: PairingPhase = .preparing
    var status: PairingStatus = .running
    var errorKey: String?
    var errorDetail: String?

    var isOTP: Bool { !(passphrase ?? "").isEmpty }
}

enum SheetRoute: Identifiable, Equatable {
    case addHost
    case pairing
    case customize(UUID)
    case hostInfo(UUID)

    var id: String {
        switch self {
        case .addHost: return "add"
        case .pairing: return "pairing"
        case .customize(let id): return "customize-\(id.uuidString)"
        case .hostInfo(let id): return "info-\(id.uuidString)"
        }
    }
}

struct AddHostResult {
    var hostID: UUID?
    var errorKey: String?
    var startedPairing: Bool = false
    var duplicate: Bool = false
}

@MainActor
final class AppModel: ObservableObject {
    // MARK: Published state

    @Published var settings: AppSettings {
        didSet {
            if oldValue != settings {
                settingsDidChange(from: oldValue)
            }
        }
    }
    @Published var hosts: [Host] = []
    @Published var sidebar: SidebarSection = .hosts
    @Published var path: [UUID] = []
    @Published var searchText: String = ""
    @Published var isRefreshing: Bool = false
    @Published var activeSheet: SheetRoute?
    @Published var pairing: PairingFlow?
    @Published var hostPendingRemoval: UUID?
    @Published var toast: Toast?
    @Published var activeStream: StreamRequest?
    @Published var streamSession: StreamSession?
    @Published var settingsCategory: SettingsCategory = .appearance
    @Published var discoveryActive: Bool = false

    let discovery = DiscoveryService()
    let ephemeral: Bool
    let demoSession: Bool

    private var refreshTask: Task<Void, Never>?
    private var pairingTask: Task<Void, Never>?
    private var discoveredBefore: Set<String> = []

    // MARK: Init

    init(demo: Bool = false, ephemeral: Bool = false, settingsOverride: AppSettings? = nil, hostsOverride: [Host]? = nil) {
        self.ephemeral = ephemeral
        self.demoSession = demo
        if let override = settingsOverride {
            self.settings = override
        } else if ephemeral {
            self.settings = AppSettings()
        } else {
            self.settings = SettingsStore.shared.settings
        }
        if let hosts = hostsOverride {
            self.hosts = hosts
        } else if demo {
            self.hosts = DemoData.hosts()
        } else if ephemeral {
            self.hosts = []
        } else {
            self.hosts = HostsStore.shared.hosts
        }
    }

    func bootstrap() {
        // Debug/preview hook: open the main window plus the demo stream window.
        if ProcessInfo.processInfo.arguments.contains("--open-demo-stream") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in
                guard let self = self else { return }
                let host = self.defaultHost
                self.launchDemoStream(hostName: host?.displayName ?? "Studio PC", appName: "Moonrise Meadow", hostID: host?.id)
                NotificationCenter.default.post(name: .moonArcOpenStream, object: nil)
            }
        }
        guard !ephemeral else { return }
        if !demoSession {
            mergeFromICloudIfNeeded()
        }
        if settings.autoDiscover && !demoSession {
            startDiscovery()
        }
        if !hosts.isEmpty {
            refreshAll(showToast: false)
        }
        startRefreshLoop()
    }

    var strings: Strings { Strings(language: settings.language) }

    // MARK: Derived lookups

    func host(_ id: UUID) -> Host? {
        hosts.first { $0.id == id }
    }

    var currentHost: Host? {
        guard let id = path.last else { return nil }
        return host(id)
    }

    var defaultHost: Host? {
        hosts.first { $0.isDefault } ?? hosts.first { $0.favorite } ?? hosts.first
    }

    func hosts(for section: SidebarSection) -> [Host] {
        var list: [Host]
        switch section {
        case .hosts:
            list = hosts
        case .favorites:
            list = hosts.filter { $0.favorite }
        case .recents:
            list = hosts.filter { $0.lastConnected != nil }
                .sorted { ($0.lastConnected ?? .distantPast) > ($1.lastConnected ?? .distantPast) }
        }
        if !settings.showOfflineHosts && section != .recents {
            list = list.filter { $0.online }
        }
        let query = searchText.trimmed.lowercased()
        if !query.isEmpty {
            list = list.filter { h in
                h.displayName.lowercased().contains(query)
                    || h.name.lowercased().contains(query)
                    || h.address.lowercased().contains(query)
                    || h.apps.contains { !$0.hidden && $0.name.lowercased().contains(query) }
            }
        }
        return list.sorted { a, b in
            if a.pinned != b.pinned { return a.pinned }
            if a.isDefault != b.isDefault { return a.isDefault }
            if a.online != b.online { return a.online }
            return a.displayName.localizedCaseInsensitiveCompare(b.displayName) == .orderedAscending
        }
    }

    /// Apps matching the current search text (used inside the host apps screen).
    func filteredApps(for host: Host) -> [RemoteApp] {
        let query = searchText.trimmed.lowercased()
        let visible = host.visibleApps
        guard !query.isEmpty else { return visible }
        return visible.filter { $0.name.lowercased().contains(query) || $0.appID == query }
    }

    // MARK: Persistence helpers

    private func persistHosts() {
        guard !ephemeral && !demoSession else { return }
        HostsStore.shared.save(hosts)
        pushToICloudIfNeeded()
    }

    private func settingsDidChange(from old: AppSettings) {
        guard !ephemeral && !demoSession else { return }
        SettingsStore.shared.settings = settings
        SettingsStore.shared.save()
    }

    func updateHost(_ id: UUID, persist: Bool = true, _ mutate: (inout Host) -> Void) {
        guard let index = hosts.firstIndex(where: { $0.id == id }) else { return }
        mutate(&hosts[index])
        if persist { persistHosts() }
    }

    // MARK: Toasts

    func showToast(_ text: String, symbol: String = "info.circle.fill") {
        let item = Toast(text: text, symbol: symbol)
        toast = item
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if self?.toast?.id == item.id {
                self?.toast = nil
            }
        }
    }

    func showToastKey(_ key: String, symbol: String = "info.circle.fill") {
        showToast(strings.t(key), symbol: symbol)
    }

    // MARK: Discovery

    func startDiscovery() {
        discoveryActive = true
        discoveredBefore = []
        discovery.start()
    }

    /// Consumes newly resolved Bonjour hosts and adds them as unpaired hosts.
    func absorbDiscoveredHosts() {
        guard settings.autoDiscover, !demoSession else { return }
        for item in discovery.discovered {
            guard !item.resolving, let address = item.address, !address.isEmpty else { continue }
            let key = item.name.lowercased()
            if discoveredBefore.contains(key) { continue }
            discoveredBefore.insert(key)
            let already = hosts.contains { $0.address.lowercased() == address.lowercased() || $0.discoveryName?.lowercased() == key }
            if already { continue }
            var host = Host(name: item.name, address: address, port: item.port ?? ApolloProtocolIDs.defaultHTTPPort)
            host.discoveryName = item.name
            hosts.append(host)
            persistHosts()
            Task { await refreshHost(host.id) }
        }
    }

    // MARK: Refresh

    func refreshAll(showToast shouldToast: Bool = true) {
        guard !isRefreshing else { return }
        isRefreshing = true
        let ids = hosts.map(\.id)
        Task {
            await withTaskGroup(of: Void.self) { group in
                for id in ids {
                    group.addTask { [weak self] in
                        await self?.refreshHost(id)
                    }
                }
            }
            self.isRefreshing = false
            if shouldToast {
                let online = self.hosts.filter { $0.online }.count
                if self.hosts.isEmpty {
                    self.showToastKey("toast.noHosts", symbol: "wifi.slash")
                } else if online == 0 {
                    self.showToastKey("toast.noHosts", symbol: "wifi.slash")
                } else {
                    self.showToastKey("toast.refreshed", symbol: "arrow.triangle.2.circlepath")
                }
            }
        }
    }

    func refreshHost(_ id: UUID) async {
        guard let snapshot = host(id) else { return }
        if snapshot.isDemo {
            try? await Task.sleep(nanoseconds: 250_000_000)
            updateHost(id) { h in
                h.online = true
                h.lastRefreshed = Date()
                h.lastSeen = Date()
                h.latencyMs = max(2, (h.latencyMs ?? 6) + Int.random(in: -1...1))
                if h.id == DemoData.atticHostID {
                    h.pairState = .unpaired
                    if !h.hasStoredCert { h.apps = []; h.appsLoaded = true }
                }
            }
            return
        }
        if let probe = await ServerClient.probe(host: snapshot) {
            let info = probe.info
            updateHost(id) { h in
                h.apply(serverInfo: info, latencyMs: probe.latencyMs, overHTTPS: probe.usedHTTPS)
            }
            guard let updated = host(id), updated.canListApps else { return }
            if let list = try? await ServerClient.fetchAppList(host: updated) {
                updateHost(id) { h in
                    h.appListPermissionDenied = list.permissionDenied
                    h.appsLoaded = true
                    h.apps = AppModel.mergeApps(existing: h.apps, incoming: list.apps)
                }
            }
        } else {
            updateHost(id) { h in
                h.online = false
                h.latencyMs = nil
                h.lastRefreshed = Date()
            }
        }
    }

    nonisolated static func mergeApps(existing: [RemoteApp], incoming: [RemoteApp]) -> [RemoteApp] {
        var byID: [String: RemoteApp] = [:]
        for app in existing { byID[app.id] = app }
        return incoming.map { newApp in
            var app = newApp
            if let old = byID[newApp.id] {
                app.pinned = old.pinned
                app.hidden = old.hidden
                app.lastPlayed = old.lastPlayed
            }
            return app
        }
    }

    private func startRefreshLoop() {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                let seconds = max(10, self?.settings.refreshInterval ?? 30)
                try? await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
                guard let self = self, !Task.isCancelled else { return }
                if self.settings.autoDiscover {
                    self.absorbDiscoveredHosts()
                }
                if self.settings.autoDiscover || !self.hosts.isEmpty {
                    self.refreshAll(showToast: false)
                }
            }
        }
    }

    // MARK: Host management

    enum HostInputError: Error { case invalid }

    nonisolated static func sanitizeAddress(_ raw: String) -> String? {
        var value = raw.trimmed
        if let range = value.range(of: "://") { value = String(value[range.upperBound...]) }
        if let slash = value.firstIndex(of: "/") { value = String(value[..<slash]) }
        if let query = value.firstIndex(of: "?") { value = String(value[..<query]) }
        // strip credentials
        if let at = value.lastIndex(of: "@") { value = String(value[value.index(after: at)...]) }
        value = value.trimmingCharacters(in: CharacterSet(charactersIn: "[] "))
        // Drop an optional ":port" suffix for hostnames / IPv4 (IPv6 keeps its colons).
        let colonCount = value.filter { $0 == ":" }.count
        if colonCount == 1, let colon = value.firstIndex(of: ":") {
            let hostPart = String(value[..<colon])
            let portPart = String(value[value.index(after: colon)...])
            if !hostPart.isEmpty, !portPart.isEmpty, portPart.allSatisfy({ $0.isNumber && $0.isASCII }), Int(portPart) != nil {
                value = hostPart
            }
        }
        guard !value.isEmpty, value.count <= 253 else { return nil }
        if isValidPairHost(value) { return value }
        // IPv6 literal (multiple colons, hex digits and dots only)
        let v6Allowed = CharacterSet(charactersIn: "0123456789abcdefABCDEF:.")
        if value.filter({ $0 == ":" }).count >= 2, value.rangeOfCharacter(from: v6Allowed.inverted) == nil { return value }
        return nil
    }

    func addHost(address: String, port: Int = ApolloProtocolIDs.defaultHTTPPort, name: String? = nil) -> (id: UUID?, duplicate: Bool) {
        guard let addr = AppModel.sanitizeAddress(address) else { return (nil, false) }
        let cleanPort = (1...65535).contains(port) ? port : ApolloProtocolIDs.defaultHTTPPort
        if let existing = hosts.first(where: { $0.normalizedAddress == addr.lowercased() && $0.port == cleanPort && !$0.isDemo }) {
            return (existing.id, true)
        }
        var host = Host(name: name?.nonEmptyTrimmed ?? addr, address: addr, port: cleanPort)
        if let n = name?.nonEmptyTrimmed { host.customName = n }
        hosts.append(host)
        persistHosts()
        return (host.id, false)
    }

    func removeHost(_ id: UUID) {
        if pairing?.hostID == id { cancelPairing() }
        if activeStream?.hostID == id { endActiveStream() }
        hosts.removeAll { $0.id == id }
        CredentialStore.shared.removeServerCert(for: id)
        persistHosts()
    }

    func forgetPairing(_ id: UUID) {
        CredentialStore.shared.removeServerCert(for: id)
        updateHost(id) { h in
            h.pairState = .unpaired
            h.hasStoredCert = false
            h.serverID = nil
            h.permissionKnown = false
            h.permissionMask = 0
            h.virtualDisplayCapable = false
            h.virtualDisplayReady = false
            h.serverCommands = []
        }
    }

    func toggleFavorite(_ id: UUID) {
        updateHost(id) { $0.favorite.toggle() }
    }

    func togglePinned(_ id: UUID) {
        updateHost(id) { $0.pinned.toggle() }
    }

    func setDefaultHost(_ id: UUID) {
        for idx in hosts.indices {
            hosts[idx].isDefault = (hosts[idx].id == id)
        }
        persistHosts()
    }

    func customizeHost(id: UUID, name: String?, emoji: String?, symbol: String?) {
        updateHost(id) { h in
            h.customName = name?.nonEmptyTrimmed
            let emojiClean = emoji?.trimmed ?? ""
            let symbolClean = symbol?.trimmed ?? ""
            if !emojiClean.isEmpty {
                h.customEmoji = emojiClean
                h.customSymbol = nil
            } else if !symbolClean.isEmpty {
                h.customSymbol = symbolClean
                h.customEmoji = nil
            } else {
                h.customEmoji = nil
                h.customSymbol = nil
            }
        }
    }

    func addDemoHosts() {
        let existingKeys = Set(hosts.map { Host.identityKey(address: $0.address, port: $0.port) })
        let demos = DemoData.hosts().filter { !existingKeys.contains(Host.identityKey(address: $0.address, port: $0.port)) }
        hosts.append(contentsOf: demos)
        persistHosts()
        showToast(strings.f("add.added", strings.t("add.demo")), symbol: "plus.circle.fill")
    }

    // MARK: Wake / test / copy

    func wakeHost(_ id: UUID) {
        guard let host = host(id) else { return }
        guard let mac = host.serverMac?.nonEmptyTrimmed else {
            showToastKey("toast.wolNoMac", symbol: "exclamationmark.triangle.fill")
            return
        }
        if WakeOnLAN.send(mac: mac, address: host.address) {
            showToastKey("toast.wolSent", symbol: "power")
        } else {
            showToastKey("toast.wolFailed", symbol: "exclamationmark.triangle.fill")
        }
    }

    func testNetwork(_ id: UUID) {
        guard let snapshot = host(id) else { return }
        Task {
            if snapshot.isDemo {
                try? await Task.sleep(nanoseconds: 400_000_000)
                let ms = snapshot.latencyMs ?? 5
                showToast(strings.f("toast.testOk", snapshot.address, ms), symbol: "checkmark.circle.fill")
                return
            }
            let start = Date()
            do {
                let (_, latency) = try await ServerClient.fetchServerInfo(host: snapshot, useHTTPS: false, timeout: 4)
                let ms = max(latency, Int(Date().timeIntervalSince(start) * 1000))
                showToast(strings.f("toast.testOk", snapshot.address, ms), symbol: "checkmark.circle.fill")
                updateHost(id) { h in h.online = true; h.latencyMs = ms; h.lastSeen = Date() }
            } catch {
                showToast(strings.f("toast.testFail", snapshot.address, (error as? ServerClientError)?.errorDescription ?? error.localizedDescription), symbol: "exclamationmark.triangle.fill")
            }
        }
    }

    func copyToPasteboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        showToastKey("toast.copied", symbol: "doc.on.doc.fill")
    }

    // MARK: Add host / pairing flow

    /// Entry point used by the Add PC sheet: handles art:// links, manual addresses and OTP pairing.
    func addHostFromSheet(address: String, port: Int, name: String, artLinkText: String) async -> AddHostResult {
        let linkText = artLinkText.trimmed

        // 1) Pairing link / OTP
        if !linkText.isEmpty {
            let link = ArtPairLink.parse(linkText)
            if let error = link.error(at: Date()) {
                let key = (error == .otpExpired || link.error != nil) ? error.messageKey : ArtLaunchError.launchTooLong.messageKey
                return AddHostResult(hostID: nil, errorKey: key)
            }
            guard let linkHost = link.host else { return AddHostResult(hostID: nil, errorKey: ArtLinkError.missingHost.messageKey) }
            let result = addHost(address: linkHost, port: link.port, name: link.name ?? name)
            guard let hostID = result.id else { return AddHostResult(hostID: nil, errorKey: "add.invalidAddress") }
            await refreshHost(hostID)
            if let otp = link.otp, !otp.isEmpty {
                beginPairing(hostID: hostID, pin: otp, passphrase: link.passphrase, presetName: link.name, fingerprint: link.fingerprint)
                return AddHostResult(hostID: hostID, startedPairing: true, duplicate: result.duplicate)
            }
            // No OTP in link: still needs a normal PIN pairing unless already paired with us.
            if let host = host(hostID), host.pairState != .paired || !host.hasStoredCert {
                beginPairing(hostID: hostID, presetName: link.name, fingerprint: link.fingerprint)
                return AddHostResult(hostID: hostID, startedPairing: true, duplicate: result.duplicate)
            }
            return AddHostResult(hostID: hostID, duplicate: result.duplicate)
        }

        // 2) Manual or discovered address
        guard let addr = AppModel.sanitizeAddress(address) else {
            return AddHostResult(hostID: nil, errorKey: "add.invalidAddress")
        }
        let result = addHost(address: addr, port: port, name: name)
        guard let hostID = result.id else { return AddHostResult(hostID: nil, errorKey: "add.invalidAddress") }
        await refreshHost(hostID)
        if let host = host(hostID) {
            if host.pairState == .paired && host.hasStoredCert {
                return AddHostResult(hostID: hostID, duplicate: result.duplicate)
            }
            if host.online || host.pairState == .unpaired || host.pairState == .unknown {
                // Only auto-start pairing when the PC answered or we could not reach it yet.
                if host.online {
                    beginPairing(hostID: hostID)
                    return AddHostResult(hostID: hostID, startedPairing: true, duplicate: result.duplicate)
                }
            }
        }
        return AddHostResult(hostID: hostID, duplicate: result.duplicate)
    }

    func beginPairing(hostID: UUID, pin: String? = nil, passphrase: String? = nil, presetName: String? = nil, fingerprint: String? = nil) {
        guard let host = host(hostID) else { return }
        let chosenPin = pin?.nonEmptyTrimmed ?? PairingService.generatePIN()
        let flow = PairingFlow(hostID: hostID, hostName: presetName ?? host.displayName, pin: chosenPin, passphrase: passphrase)
        pairing = flow
        activeSheet = .pairing
        if host.isDemo {
            runDemoPairing(flowID: flow.id)
            return
        }
        pairingTask?.cancel()
        pairingTask = Task { [weak self] in
            await self?.runRealPairing(flowID: flow.id, hostID: hostID, pin: chosenPin, passphrase: passphrase, fingerprint: fingerprint)
        }
    }

    func cancelPairing() {
        pairingTask?.cancel()
        pairingTask = nil
        pairing = nil
        if activeSheet == .pairing { activeSheet = nil }
    }

    /// Closes the pairing sheet; optionally jumps straight to the new PC's apps.
    func completePairing(openApps: Bool) {
        let hostID = pairing?.hostID
        pairingTask = nil
        pairing = nil
        activeSheet = nil
        if openApps, let hostID = hostID, host(hostID) != nil {
            if sidebar != .hosts { sidebar = .hosts }
            path = [hostID]
        }
    }

    private func runDemoPairing(flowID: UUID) {
        pairingTask?.cancel()
        pairingTask = Task { [weak self] in
            for phase in [PairingPhase.serverinfo, .certificate, .challenge, .secret, .finalizing] {
                try? await Task.sleep(nanoseconds: 320_000_000)
                guard let self = self, self.pairing?.id == flowID else { return }
                self.pairing?.phase = phase
            }
            try? await Task.sleep(nanoseconds: 280_000_000)
            guard let self = self, var flow = self.pairing, flow.id == flowID else { return }
            flow.status = .success
            flow.phase = .done
            self.pairing = flow
            self.updateHost(flow.hostID) { h in
                h.pairState = .paired
                h.hasStoredCert = true
                h.permissionKnown = true
                h.permissionMask = ApolloPermissions.all.rawValue
                h.virtualDisplayCapable = true
                h.virtualDisplayReady = true
                h.serverCommands = ["Lock PC", "Sleep"]
                if h.id == DemoData.atticHostID {
                    var list: [RemoteApp] = []
                    let names = [("Stardew Valley", "31"), ("Terraria", "32"), ("Steam", "33")]
                    for (i, item) in names.enumerated() {
                        var app = RemoteApp(id: "", appID: item.1, name: item.0)
                        app.uuid = "BB2A7E4B-5D6F-4A8B-9C0D-ABCDEF01234\(i)"
                        app.orderIndex = i
                        app.id = app.stableID
                        list.append(app)
                    }
                    h.apps = list
                    h.appsLoaded = true
                    h.appListPermissionDenied = false
                }
            }
            self.showToast(self.strings.f("toast.paired", self.host(flow.hostID)?.displayName ?? flow.hostName), symbol: "checkmark.circle.fill")
        }
    }

    private func runRealPairing(flowID: UUID, hostID: UUID, pin: String, passphrase: String?, fingerprint: String? = nil) async {
        guard var snapshot = host(hostID) else { return }
        // Make sure we know the app version / HTTPS port before pairing.
        if (snapshot.serverAppVersion ?? "").isEmpty {
            if let probe = await ServerClient.probe(host: snapshot, timeout: 4) {
                updateHost(hostID) { h in h.apply(serverInfo: probe.info, latencyMs: probe.latencyMs, overHTTPS: probe.usedHTTPS) }
                snapshot = host(hostID) ?? snapshot
            }
        }
        let registered = snapshot.hasStoredCert || snapshot.pairState == .paired
        let service = PairingService(address: snapshot.address,
                                     httpPort: snapshot.port,
                                     httpsPort: snapshot.httpsPort,
                                     pin: pin,
                                     passphrase: passphrase,
                                     appVersion: snapshot.serverAppVersion ?? "",
                                     serverState: snapshot.serverState,
                                     expectedServerID: registered ? snapshot.serverID : nil,
                                     expectedFingerprint: fingerprint,
                                     deviceName: "MoonArc Mac")
        let result = await service.run { [weak self] phase in
            Task { @MainActor in
                if self?.pairing?.id == flowID {
                    self?.pairing?.phase = phase
                }
            }
        }
        guard self.pairing?.id == flowID else { return }
        switch result {
        case .success(let pem, let serverID):
            CredentialStore.shared.storeServerCert(pem: pem, for: hostID)
            self.updateHost(hostID) { h in
                h.hasStoredCert = true
                h.pairState = .paired
                if let sid = serverID { h.serverID = sid }
            }
            self.pairing?.status = .success
            self.pairing?.phase = .done
            let name = self.host(hostID)?.displayName ?? snapshot.displayName
            self.showToast(self.strings.f("toast.paired", name), symbol: "checkmark.circle.fill")
            await self.refreshHost(hostID)
        case .failure(let status, let detail):
            self.pairing?.status = .failed
            self.pairing?.errorKey = PairingService.failureKey(status: status)
            self.pairing?.errorDetail = detail
        case .cancelled:
            self.pairing = nil
        }
    }

    // MARK: App actions

    func toggleAppPin(hostID: UUID, appID: String) {
        updateHost(hostID) { h in
            guard let idx = h.apps.firstIndex(where: { $0.id == appID }) else { return }
            h.apps[idx].pinned.toggle()
        }
    }

    func toggleAppHidden(hostID: UUID, appID: String) {
        updateHost(hostID) { h in
            guard let idx = h.apps.firstIndex(where: { $0.id == appID }) else { return }
            h.apps[idx].hidden.toggle()
        }
    }

    func exportArt(for host: Host, app: RemoteApp) -> String {
        ArtLaunchLink.artFileString(for: host, app: app)
    }

    func shareText(for host: Host, app: RemoteApp) -> String {
        let url = ArtLaunchLink.launchURLString(for: host, app: app)
        let encoded = url.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? url
        if let schemeRange = encoded.range(of: "art%3A%2F%2Flaunch%3F") {
            _ = schemeRange
        }
        // Prefer an unescaped, pasteable art://launch link.
        return strings.f("apps.share.text", app.name, host.displayName,
                         (host.legacyUniqueID ?? host.serverID ?? "").addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "",
                         host.displayName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "",
                         (app.uuid ?? "").addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "",
                         app.name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "",
                         app.appID)
    }

    // MARK: Clipboard (Apollo /actions/clipboard)

    @discardableResult
    func sendClipboard(to hostID: UUID) async -> Bool {
        guard let host = host(hostID) else { return false }
        if host.isDemo {
            showToastKey("toast.clipboardSent", symbol: "doc.on.clipboard.fill")
            return true
        }
        guard host.pairState == .paired, host.hasStoredCert else {
            showToastKey("toast.notPaired", symbol: "exclamationmark.triangle.fill")
            return false
        }
        guard host.canSetClipboard else {
            showToastKey("toast.clipboardDenied", symbol: "exclamationmark.triangle.fill")
            return false
        }
        let text = NSPasteboard.general.string(forType: .string) ?? ""
        do {
            try await ServerClient.sendClipboard(host: host, text: text)
            showToastKey("toast.clipboardSent", symbol: "doc.on.clipboard.fill")
            return true
        } catch {
            showToast((error as? ServerClientError)?.errorDescription ?? error.localizedDescription, symbol: "exclamationmark.triangle.fill")
            return false
        }
    }

    @discardableResult
    func fetchClipboard(from hostID: UUID) async -> Bool {
        guard let host = host(hostID) else { return false }
        if host.isDemo {
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString("Hello from \(host.displayName)", forType: .string)
            showToastKey("toast.clipboardFetched", symbol: "doc.on.clipboard.fill")
            return true
        }
        guard host.pairState == .paired, host.hasStoredCert else {
            showToastKey("toast.notPaired", symbol: "exclamationmark.triangle.fill")
            return false
        }
        guard host.canReadClipboard else {
            showToastKey("toast.clipboardDenied", symbol: "exclamationmark.triangle.fill")
            return false
        }
        do {
            let text = try await ServerClient.fetchClipboard(host: host)
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(text, forType: .string)
            showToastKey("toast.clipboardFetched", symbol: "doc.on.clipboard.fill")
            return true
        } catch {
            showToast((error as? ServerClientError)?.errorDescription ?? error.localizedDescription, symbol: "exclamationmark.triangle.fill")
            return false
        }
    }

    // MARK: Streaming hand-off

    func prepareStream(_ request: StreamRequest) {
        streamSession?.stop()
        activeStream = request
        let hostSnapshot = request.hostID.flatMap { host($0) }
        let session = StreamSession(request: request, host: hostSnapshot, settings: settings)
        streamSession = session
    }

    func launch(hostID: UUID, appID: String) {
        guard let host = host(hostID), let app = host.apps.first(where: { $0.id == appID }) else { return }
        let demo = host.isDemo
        updateHost(hostID) { h in
            h.lastConnected = Date()
            if let idx = h.apps.firstIndex(where: { $0.id == appID }) { h.apps[idx].lastPlayed = Date() }
        }
        let request = StreamRequest(hostID: hostID,
                                    appID: appID,
                                    demo: demo,
                                    hostName: host.displayName,
                                    appName: app.name,
                                    appUUID: app.uuid,
                                    isRemoteInput: app.isRemoteInput,
                                    isTerminate: app.isTerminate)
        prepareStream(request)
    }

    func launchDemoStream(hostName: String, appName: String, hostID: UUID? = nil) {
        let request = StreamRequest(hostID: hostID,
                                    appID: nil,
                                    demo: true,
                                    hostName: hostName,
                                    appName: appName)
        prepareStream(request)
    }

    func endActiveStream() {
        streamSession?.stop()
        streamSession = nil
        activeStream = nil
    }

    // MARK: Reset

    func resetSettings() {
        let language = settings.language
        var fresh = AppSettings()
        fresh.language = language
        settings = fresh
        showToastKey("toast.reset", symbol: "arrow.counterclockwise")
    }

    func resetHosts() {
        for host in hosts { CredentialStore.shared.removeServerCert(for: host.id) }
        hosts = []
        persistHosts()
    }


    // MARK: Deep links, .art files and drops

    func handleIncomingURL(_ url: URL) {
        if url.isFileURL {
            handleFileURL(url)
            return
        }
        if url.scheme?.lowercased() == "art" {
            handleArtLink(url.absoluteString)
        }
    }

    func handleArtLink(_ text: String) {
        let trimmed = text.trimmed
        let launch = ArtLaunchLink.parseURLString(trimmed)
        if launch.isValid {
            handleArtLaunch(launch)
            return
        }
        let pair = ArtPairLink.parse(trimmed)
        if let error = pair.error(at: Date()) {
            showToast(strings.t(error.messageKey), symbol: "exclamationmark.triangle.fill")
            return
        }
        Task {
            let result = await addHostFromSheet(address: pair.host ?? "", port: pair.port, name: pair.name ?? "", artLinkText: trimmed)
            if let key = result.errorKey {
                showToast(strings.t(key), symbol: "exclamationmark.triangle.fill")
            }
        }
    }

    func handleFileURL(_ url: URL) {
        guard let data = try? Data(contentsOf: url) else {
            showToastKey("toast.artReadFailed", symbol: "exclamationmark.triangle.fill")
            return
        }
        let link = ArtLaunchLink.parseFileData(data)
        if link.isValid {
            handleArtLaunch(link)
        } else if let error = link.error {
            showToast(strings.t(error.messageKey), symbol: "exclamationmark.triangle.fill")
        }
    }

    func handleArtLaunch(_ link: ArtLaunchLink) {
        guard let host = findHost(for: link) else {
            showToastKey("toast.artUnknownHost", symbol: "questionmark.circle.fill")
            return
        }
        let app = host.apps.first { app in
            if let uuid = link.appUUID, let hostUUID = app.uuid?.lowercased(), hostUUID == uuid { return true }
            if let appID = link.appID, app.appID == appID { return true }
            return false
        }
        guard let app = app else {
            showToastKey("toast.artUnknownApp", symbol: "questionmark.circle.fill")
            return
        }
        if sidebar != .hosts { sidebar = .hosts }
        path = [host.id]
        launch(hostID: host.id, appID: app.id)
        NotificationCenter.default.post(name: .moonArcOpenStream, object: nil)
        showToastKey("toast.art", symbol: "link.badge.plus")
    }

    private func findHost(for link: ArtLaunchLink) -> Host? {
        if let uuid = link.hostUUID?.lowercased(), !uuid.isEmpty {
            if let match = hosts.first(where: { h in
                if let legacy = h.legacyUniqueID?.lowercased(), legacy == uuid { return true }
                if let sid = h.serverID?.lowercased(), sid == uuid || sid == "spki-\(uuid)" { return true }
                return false
            }) {
                return match
            }
        }
        if let name = link.hostName?.lowercased(), !name.isEmpty {
            if let match = hosts.first(where: { $0.displayName.lowercased() == name || $0.name.lowercased() == name || $0.address.lowercased() == name }) {
                return match
            }
        }
        return nil
    }

    /// Handles files (.art, text links) dropped onto the main window.
    func handleDrop(providers: [NSItemProvider]) -> Bool {
        var handled = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                handled = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { [weak self] item, _ in
                    var url: URL?
                    if let data = item as? Data { url = URL(dataRepresentation: data, relativeTo: nil) }
                    else if let u = item as? URL { url = u }
                    guard let fileURL = url else { return }
                    DispatchQueue.main.async { self?.handleFileURL(fileURL) }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) || provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                handled = true
                let typeID = provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) ? UTType.url.identifier : UTType.plainText.identifier
                provider.loadItem(forTypeIdentifier: typeID, options: nil) { [weak self] item, _ in
                    var text: String?
                    if let url = item as? URL { text = url.absoluteString }
                    else if let data = item as? Data { text = String(data: data, encoding: .utf8) }
                    else if let s = item as? String { text = s }
                    guard let value = text, !value.isEmpty else { return }
                    DispatchQueue.main.async { self?.handleArtLink(value) }
                }
            }
        }
        return handled
    }

    // MARK: iCloud Drive sync (tiny JSON mirror)

    private func pushToICloudIfNeeded() {
        guard settings.iCloudSync, let dir = AppPaths.iCloudDriveMoonArcDirectory else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        JSONStore.save(hosts, to: dir.appendingPathComponent("hosts.json"))
    }

    private func mergeFromICloudIfNeeded() {
        guard settings.iCloudSync, let dir = AppPaths.iCloudDriveMoonArcDirectory else { return }
        let file = dir.appendingPathComponent("hosts.json")
        guard let remote = JSONStore.load([Host].self, from: file) else {
            pushToICloudIfNeeded()
            return
        }
        var merged = hosts
        let keys = Set(merged.map { "\($0.normalizedAddress):\($0.port)" })
        for var r in remote where !keys.contains("\(r.normalizedAddress):\(r.port)") {
            r.id = UUID()
            r.hasStoredCert = false
            r.online = false
            r.serverID = nil
            r.pairState = r.pairState == .paired ? .unknown : r.pairState
            merged.append(r)
        }
        if merged.count != hosts.count {
            hosts = merged
            persistHosts()
        }
    }

    // MARK: Snapshot / demo helpers

    static func previewModel(section: SidebarSection = .hosts, language: AppLanguage = .en, dark: Bool = false, path: [UUID] = [], search: String = "") -> AppModel {
        var settings = AppSettings()
        settings.language = language
        settings.appearance = dark ? .dark : .light
        let model = AppModel(demo: false, ephemeral: true, settingsOverride: settings, hostsOverride: DemoData.hosts())
        model.sidebar = section
        model.path = path
        model.searchText = search
        return model
    }
}
