//
//  Models.swift
//  MoonArc for macOS
//
//  Codable domain models: hosts, apps, settings, stream presets.
//

import Foundation

// MARK: - Apollo identifiers

enum ApolloProtocolIDs {
    static let remoteInputUUID = "8CB5C136-DA67-4F99-B4A1-F9CD35005CF4"
    static let terminateUUID = "E16CBE1B-295D-4632-9A76-EC4180C857D3"
    static let fakePermissionDeniedAppID = "114514"
    static let defaultHTTPPort = 47989
    static let defaultHTTPSPort = 47984
    static let streamPort = 47998

    static func isRemoteInput(uuid: String?) -> Bool {
        guard let uuid = uuid?.trimmingCharacters(in: .whitespacesAndNewlines), !uuid.isEmpty else { return false }
        return uuid.caseInsensitiveCompare(remoteInputUUID) == .orderedSame
    }

    static func isTerminate(uuid: String?) -> Bool {
        guard let uuid = uuid?.trimmingCharacters(in: .whitespacesAndNewlines), !uuid.isEmpty else { return false }
        return uuid.caseInsensitiveCompare(terminateUUID) == .orderedSame
    }
}

// MARK: - Apollo permissions

struct ApolloPermissions: OptionSet, Codable, Hashable {
    let rawValue: UInt32

    static let inputs        = ApolloPermissions(rawValue: 0x00001F00)
    static let clipboardSet  = ApolloPermissions(rawValue: 0x00010000)
    static let clipboardRead = ApolloPermissions(rawValue: 0x00020000)
    static let fileUpload    = ApolloPermissions(rawValue: 0x00040000)
    static let fileDownload  = ApolloPermissions(rawValue: 0x00080000)
    static let serverCommand = ApolloPermissions(rawValue: 0x00100000)
    static let list          = ApolloPermissions(rawValue: 0x01000000)
    static let view          = ApolloPermissions(rawValue: 0x02000000)
    static let launch        = ApolloPermissions(rawValue: 0x04000000)
    static let all           = ApolloPermissions(rawValue: 0x071F1F00)
}

// MARK: - Remote app

enum AppKind: String, Codable {
    case normal
    case remoteInput
    case terminate
}

struct RemoteApp: Codable, Identifiable, Hashable {
    /// Stable identifier: lowercase UUID when available, otherwise `app:<id>`.
    var id: String
    var appID: String
    var name: String
    var uuid: String?
    var orderIndex: Int = -1
    var hdrSupported: Bool = false
    var pinned: Bool = false
    var hidden: Bool = false
    var lastPlayed: Date?

    var kind: AppKind {
        if ApolloProtocolIDs.isRemoteInput(uuid: uuid) { return .remoteInput }
        if ApolloProtocolIDs.isTerminate(uuid: uuid) { return .terminate }
        return .normal
    }

    var isRemoteInput: Bool { kind == .remoteInput }
    var isTerminate: Bool { kind == .terminate }

    var stableID: String {
        if let uuid = uuid?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !uuid.isEmpty {
            return uuid
        }
        return "app:\(appID)"
    }
}

// MARK: - Host

enum PairState: String, Codable {
    case unknown
    case unpaired
    case paired
}

struct Host: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var customName: String?
    var customEmoji: String?
    var customSymbol: String?
    var address: String
    var port: Int = 47989
    var httpsPort: Int = 47984

    /// Legacy unique id from `/serverinfo` (`<uniqueid>`), used for `/launch?uniqueid=`.
    var legacyUniqueID: String?
    /// Deterministic TLS identity (`spki-…` from moonlight-common-c).
    var serverID: String?

    var pairState: PairState = .unknown
    var hasStoredCert: Bool = false
    var online: Bool = false
    var latencyMs: Int? = nil
    var lastSeen: Date? = nil
    var lastRefreshed: Date? = nil

    var serverState: String? = nil
    var currentGame: String? = nil
    var currentGameUUID: String? = nil
    var serverCodecModeSupport: Int = 0
    var serverAppVersion: String? = nil
    var gfeVersion: String? = nil
    var serverHostname: String? = nil
    var serverMac: String? = nil
    var permissionKnown: Bool = false
    var permissionMask: UInt32 = 0
    var virtualDisplayCapable: Bool = false
    var virtualDisplayReady: Bool = false
    var serverCommands: [String] = []

    var apps: [RemoteApp] = []
    var appsLoaded: Bool = false
    var appListPermissionDenied: Bool = false

    var favorite: Bool = false
    var pinned: Bool = false
    var isDefault: Bool = false
    var lastConnected: Date? = nil
    var discoveryName: String? = nil
    var isDemo: Bool = false

    var displayName: String {
        if let custom = customName?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty { return custom }
        return name
    }

    var normalizedAddress: String { address.lowercased() }

    var isBusy: Bool { (serverState ?? "").hasSuffix("_SERVER_BUSY") }
    var isNvidiaServer: Bool { (serverState ?? "").contains("MJOLNIER") || (serverState ?? "").contains("MJOLNIR") }

    var permissions: ApolloPermissions? {
        permissionKnown ? ApolloPermissions(rawValue: permissionMask) : nil
    }

    var apolloFeatures: [String] {
        guard permissionKnown else { return [] }
        var out: [String] = []
        let mask = ApolloPermissions(rawValue: permissionMask)
        if mask.contains(.clipboardRead) || mask.contains(.clipboardSet) { out.append("clipboard") }
        if mask.contains(.serverCommand) { out.append("servercmd") }
        if virtualDisplayCapable { out.append("virtualdisplay") }
        if mask.contains(.launch) { out.append("launch") }
        if mask.contains(.list) { out.append("list") }
        if mask.contains(.view) { out.append("view") }
        return out
    }

    /// Ordered server commands, fail-closed: requires the Apollo `server_cmd` permission.
    var permittedServerCommands: [String] {
        guard let perms = permissions, perms.contains(.serverCommand) else { return [] }
        return serverCommands
    }

    var canLaunch: Bool {
        guard let perms = permissions else { return true }
        return perms.contains(.launch)
    }

    var canListApps: Bool {
        guard let perms = permissions else { return true }
        return perms.contains(.list)
    }

    var canSetClipboard: Bool {
        guard let perms = permissions else { return true }
        return perms.contains(.clipboardSet)
    }

    var canReadClipboard: Bool {
        guard let perms = permissions else { return true }
        return perms.contains(.clipboardRead)
    }

    var runningAppUUID: String? {
        guard isBusy else { return nil }
        let value = (currentGameUUID ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value != "0" else { return nil }
        return value.lowercased()
    }

    var visibleApps: [RemoteApp] {
        apps.filter { !$0.hidden }
            .sorted { a, b in
                if a.pinned != b.pinned { return a.pinned }
                let ia = a.orderIndex < 0 ? Int.max : a.orderIndex
                let ib = b.orderIndex < 0 ? Int.max : b.orderIndex
                if ia != ib { return ia < ib }
                return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }
    }

    var favoriteApps: [RemoteApp] { visibleApps.filter { $0.pinned } }

    func isRunning(app: RemoteApp) -> Bool {
        guard let running = runningAppUUID else { return false }
        if let uuid = app.uuid?.lowercased(), !uuid.isEmpty { return uuid == running }
        let token = (currentGame ?? "").lowercased()
        return !token.isEmpty && token != "0" && (token == app.name.lowercased() || token == app.appID)
    }

    static func identityKey(address: String, port: Int) -> String {
        "\(address.lowercased()):\(port)"
    }
}

// MARK: - Streaming preferences

enum ResolutionPreset: String, Codable, CaseIterable, Identifiable {
    case p720, p1080, p1440, p4k, custom
    var id: String { rawValue }

    var size: CGSize? {
        switch self {
        case .p720: return CGSize(width: 1280, height: 720)
        case .p1080: return CGSize(width: 1920, height: 1080)
        case .p1440: return CGSize(width: 2560, height: 1440)
        case .p4k: return CGSize(width: 3840, height: 2160)
        case .custom: return nil
        }
    }

    var label: String {
        switch self {
        case .p720: return "720p"
        case .p1080: return "1080p"
        case .p1440: return "1440p"
        case .p4k: return "4K"
        case .custom: return "Custom"
        }
    }
}

enum AudioMode: String, Codable, CaseIterable, Identifiable {
    case stereo, surround51, surround71
    var id: String { rawValue }

    /// Same encoding as `MAKE_AUDIO_CONFIGURATION(channels, channelMask)` in Limelight.h
    /// (function-like C macros are not imported into Swift).
    var audioConfiguration: Int {
        switch self {
        case .stereo: return (2 << 16) | 0x3
        case .surround51: return (6 << 16) | 0x3F
        case .surround71: return (8 << 16) | 0x63F
        }
    }

    /// Same encoding as `SURROUNDAUDIOINFO_FROM_AUDIO_CONFIGURATION(x)`.
    var surroundAudioInfo: Int {
        switch self {
        case .stereo: return (2 << 16) | 0x3
        case .surround51: return (6 << 16) | 0x3F
        case .surround71: return (8 << 16) | 0x63F
        }
    }

    var label: String {
        switch self {
        case .stereo: return "Stereo"
        case .surround51: return "5.1"
        case .surround71: return "7.1"
        }
    }
}

enum VideoCodecPref: String, Codable, CaseIterable, Identifiable {
    case auto, h264, hevc
    var id: String { rawValue }

    var titleKey: String { "codec.\(rawValue)" }
}

struct StreamPreset: Identifiable, Hashable {
    let id: String
    let titleEN: String
    let titleFR: String
    let subtitleEN: String
    let subtitleFR: String
    let width: Int
    let height: Int
    let fps: Int
    let bitrateKbps: Int
    let codec: VideoCodecPref
    let hdr: Bool
    let customRefresh: Bool
    let refreshMilliHz: Int

    static let all: [StreamPreset] = [
        StreamPreset(id: "balanced", titleEN: "Balanced", titleFR: "Équilibré",
                     subtitleEN: "1080p · 60 fps · 20 Mbps · Auto codec", subtitleFR: "1080p · 60 i/s · 20 Mbit/s · codec auto",
                     width: 1920, height: 1080, fps: 60, bitrateKbps: 20000, codec: .auto, hdr: false,
                     customRefresh: false, refreshMilliHz: 60000),
        StreamPreset(id: "quality", titleEN: "Quality", titleFR: "Qualité",
                     subtitleEN: "1440p · 60 fps · 40 Mbps · HEVC", subtitleFR: "1440p · 60 i/s · 40 Mbit/s · HEVC",
                     width: 2560, height: 1440, fps: 60, bitrateKbps: 40000, codec: .hevc, hdr: false,
                     customRefresh: false, refreshMilliHz: 60000),
        StreamPreset(id: "4khdr", titleEN: "4K HDR", titleFR: "4K HDR",
                     subtitleEN: "4K · 60 fps · 80 Mbps · HEVC Main10 HDR", subtitleFR: "4K · 60 i/s · 80 Mbit/s · HEVC Main10 HDR",
                     width: 3840, height: 2160, fps: 60, bitrateKbps: 80000, codec: .hevc, hdr: true,
                     customRefresh: false, refreshMilliHz: 60000),
        StreamPreset(id: "fast", titleEN: "Fast action", titleFR: "Action rapide",
                     subtitleEN: "1080p · 120 fps · 30 Mbps · H.264", subtitleFR: "1080p · 120 i/s · 30 Mbit/s · H.264",
                     width: 1920, height: 1080, fps: 120, bitrateKbps: 30000, codec: .h264, hdr: false,
                     customRefresh: true, refreshMilliHz: 120000),
        StreamPreset(id: "low", titleEN: "Low bandwidth", titleFR: "Petite connexion",
                     subtitleEN: "720p · 60 fps · 8 Mbps · Auto codec", subtitleFR: "720p · 60 i/s · 8 Mbit/s · codec auto",
                     width: 1280, height: 720, fps: 60, bitrateKbps: 8000, codec: .auto, hdr: false,
                     customRefresh: false, refreshMilliHz: 60000),
    ]
}

// MARK: - App settings

struct AppSettings: Codable, Equatable {
    // Appearance
    var typography: TypographyKind = .rounded
    var appearance: AppearanceMode = .system
    var highContrast: Bool = false
    var cleanHostCards: Bool = false
    var language: AppLanguage = AppLanguage.systemDefault()

    // Streaming
    var resolutionPreset: ResolutionPreset = .p1080
    var customWidth: Int = 1920
    var customHeight: Int = 1080
    var fps: Int = 60
    var fractionalRefresh: Bool = false
    var bitrateKbps: Int = 20000
    var codec: VideoCodecPref = .auto
    var hdr: Bool = false
    var audioMode: AudioMode = .stereo
    var customRefreshRate: Bool = false
    var refreshRateMilliHz: Int = 60000
    var virtualDisplay: Bool = false
    var scaleFactor: Int = 100
    var optimizeGameSettings: Bool = true
    var playAudioOnPC: Bool = false
    var statisticsOverlay: Bool = true
    var clipboardSync: Bool = false
    var preferredPresetID: String? = "balanced"

    // Controls
    var captureKeyboard: Bool = true
    var captureMouse: Bool = true
    var mouseSensitivity: Double = 1.0
    var invertScroll: Bool = false
    var gamepadEnabled: Bool = true
    var swapABButtons: Bool = false

    // Network & sync
    var autoDiscover: Bool = true
    var showOfflineHosts: Bool = true
    var refreshInterval: Int = 30
    var iCloudSync: Bool = false

    // Diagnostics
    var lastSelftestPassed: Bool? = nil

    static func defaultLanguage() -> AppLanguage { AppLanguage.systemDefault() }

    var resolution: CGSize {
        if let size = resolutionPreset.size { return size }
        return CGSize(width: max(320, customWidth), height: max(240, customHeight))
    }

    /// Requested FPS value as sent in `/launch?mode=WxHxFPS`.
    var launchFPSValue: Int {
        if customRefreshRate {
            return refreshRateMilliHz % 1000 == 0 ? refreshRateMilliHz / 1000 : refreshRateMilliHz
        }
        if fractionalRefresh && fps == 60 { return 59940 }
        return fps
    }

    var clientRefreshRateX100: Int {
        if customRefreshRate { return refreshRateMilliHz / 10 }
        if fractionalRefresh && fps == 60 { return 5994 }
        return fps * 100
    }

    /// Codec mask offered to the host, intersected with host capabilities at launch time.
    var supportedVideoFormats: Int {
        // Mirrors VIDEO_FORMAT_* in Limelight.h.
        let h264 = 0x00000001
        let hevc = 0x00000100
        let hevcMain10 = 0x00000200
        var mask = 0
        switch codec {
        case .auto:
            mask = h264 | hevc
            if hdr { mask |= hevcMain10 }
        case .h264:
            mask = h264
        case .hevc:
            mask = hevc
            if hdr { mask |= hevcMain10 }
        }
        return mask
    }

    mutating func apply(_ preset: StreamPreset) {
        resolutionPreset = .custom
        customWidth = preset.width
        customHeight = preset.height
        fps = preset.fps
        bitrateKbps = preset.bitrateKbps
        codec = preset.codec
        hdr = preset.hdr
        customRefreshRate = preset.customRefresh
        refreshRateMilliHz = preset.refreshMilliHz
        preferredPresetID = preset.id
    }

    mutating func normalize() {
        fps = min(max(fps, 10), 240)
        bitrateKbps = min(max(bitrateKbps, 1000), 200000)
        customWidth = min(max(customWidth, 320), 7680)
        customHeight = min(max(customHeight, 240), 4320)
        scaleFactor = min(max(scaleFactor, 50), 200)
        refreshRateMilliHz = min(max(refreshRateMilliHz, 30000), 500000)
        mouseSensitivity = min(max(mouseSensitivity, 0.2), 4.0)
        refreshInterval = min(max(refreshInterval, 10), 300)
    }
}
