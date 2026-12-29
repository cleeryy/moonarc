//
//  DemoData.swift
//  MoonArc for macOS
//
//  Sample hosts/apps used by the preview mode (`--demo`, `MOONARC_DEMO=1`),
//  the "Add demo PCs" action, the snapshot renderer and the self-test.
//

import Foundation

enum DemoData {
    static let roseHostID = UUID(uuidString: "11111111-1111-4111-8111-111111111111")!
    static let livingRoomHostID = UUID(uuidString: "22222222-2222-4222-8222-222222222222")!
    static let travelHostID = UUID(uuidString: "33333333-3333-4333-8333-333333333333")!
    static let atticStorageHostID = UUID(uuidString: "44444444-4444-4444-8444-444444444444")!
    static let atticHostID = atticStorageHostID

    private static func app(_ id: String, _ name: String, uuid: String? = nil, idx: Int, hdr: Bool = false, pinned: Bool = false, playedDaysAgo: Double? = nil) -> RemoteApp {
        var app = RemoteApp(id: "", appID: id, name: name)
        app.uuid = uuid
        app.orderIndex = idx
        app.hdrSupported = hdr
        app.pinned = pinned
        app.lastPlayed = playedDaysAgo.map { Date().addingTimeInterval(-$0 * 86400) }
        app.id = app.stableID
        return app
    }

    static func studioPC() -> Host {
        var host = Host(id: roseHostID, name: "Studio PC", address: "192.168.1.42")
        host.customSymbol = "gamecontroller.fill"
        host.httpsPort = 47984
        host.legacyUniqueID = "A1B2C3D4E5F60718"
        host.serverID = "spki-7f3c9a1b2d4e5f60718293a4b5c6d7e8f90123456789abcdef0123456789abcd"
        host.pairState = .paired
        host.hasStoredCert = true
        host.online = true
        host.latencyMs = 4
        host.lastSeen = Date().addingTimeInterval(-20)
        host.lastRefreshed = Date()
        host.serverState = "SUNSHINE_SERVER_FREE"
        host.currentGame = "0"
        host.currentGameUUID = "0"
        host.serverCodecModeSupport = 0x00000301 // H.264 + HEVC + HEVC Main10
        host.serverAppVersion = "Apollo 0.3.2"
        host.gfeVersion = nil
        host.serverHostname = "Studio-PC"
        host.permissionKnown = true
        host.permissionMask = ApolloPermissions.all.rawValue
        host.virtualDisplayCapable = true
        host.virtualDisplayReady = true
        host.serverCommands = ["Lock PC", "Sleep", "Steam Big Picture", "Toggle HDR"]
        host.favorite = true
        host.pinned = true
        host.isDefault = true
        host.lastConnected = Date().addingTimeInterval(-3600 * 5)
        host.apps = [
            app("0", "Cyberpunk 2077", uuid: "7E1F6D0A-1C2B-4F3E-9A8B-111111111111", idx: 0, hdr: true, pinned: true, playedDaysAgo: 0.2),
            app("1", "Baldur's Gate 3", uuid: "7E1F6D0A-1C2B-4F3E-9A8B-222222222222", idx: 1, hdr: true, playedDaysAgo: 3),
            app("2", "Hollow Knight", uuid: "7E1F6D0A-1C2B-4F3E-9A8B-333333333333", idx: 2),
            app("3", "Stardew Valley", uuid: "7E1F6D0A-1C2B-4F3E-9A8B-444444444444", idx: 3, pinned: true, playedDaysAgo: 9),
            app("4", "Hades II", uuid: "7E1F6D0A-1C2B-4F3E-9A8B-555555555555", idx: 4),
            app("5", "Steam", uuid: "7E1F6D0A-1C2B-4F3E-9A8B-666666666666", idx: 5),
            app("6", "Desktop", uuid: "7E1F6D0A-1C2B-4F3E-9A8B-777777777777", idx: 6),
            app("7", "Playnite", uuid: "7E1F6D0A-1C2B-4F3E-9A8B-888888888888", idx: 7),
            app("8", "RetroArch", uuid: "7E1F6D0A-1C2B-4F3E-9A8B-999999999999", idx: 8),
            app("9", "Remote Input", uuid: ApolloProtocolIDs.remoteInputUUID, idx: 90),
            app("10", "Terminate App", uuid: ApolloProtocolIDs.terminateUUID, idx: 91),
        ]
        host.appsLoaded = true
        return host
    }

    static func salonPC() -> Host {
        var host = Host(id: livingRoomHostID, name: "Living Room PC", address: "192.168.1.51")
        host.customSymbol = "sofa.fill"
        host.httpsPort = 47984
        host.legacyUniqueID = "B2C3D4E5F6071829"
        host.serverID = "spki-8a4d0b2c3e5f60718293a4b5c6d7e8f90123456789abcdef0123456789abcdef0"
        host.pairState = .paired
        host.hasStoredCert = true
        host.online = true
        host.latencyMs = 9
        host.lastSeen = Date().addingTimeInterval(-45)
        host.lastRefreshed = Date()
        host.serverState = "SUNSHINE_SERVER_BUSY"
        host.currentGame = "Celeste"
        host.currentGameUUID = "9C2A7E4B-5D6F-4A8B-9C0D-ABCDEF012345"
        host.serverCodecModeSupport = 0x00000101 // H.264 + HEVC
        host.serverAppVersion = "Sunshine 0.23.1"
        host.serverHostname = "Salon-PC"
        host.permissionKnown = true
        host.permissionMask = ApolloPermissions(rawValue: 0x02000000 | 0x04000000).rawValue // view + launch only
        host.favorite = true
        host.lastConnected = Date().addingTimeInterval(-3600 * 26)
        var celeste = app("11", "Celeste", uuid: "9C2A7E4B-5D6F-4A8B-9C0D-ABCDEF012345", idx: 0, pinned: true, playedDaysAgo: 0.1)
        celeste.pinned = true
        host.apps = [
            celeste,
            app("12", "It Takes Two", uuid: "9C2A7E4B-5D6F-4A8B-9C0D-ABCDEF012346", idx: 1, playedDaysAgo: 6),
            app("13", "Stardew Valley", uuid: "9C2A7E4B-5D6F-4A8B-9C0D-ABCDEF012347", idx: 2),
            app("14", "Steam", uuid: "9C2A7E4B-5D6F-4A8B-9C0D-ABCDEF012348", idx: 3),
            app("15", "Moonlight Demo", uuid: "9C2A7E4B-5D6F-4A8B-9C0D-ABCDEF012349", idx: 4),
        ]
        host.appsLoaded = true
        return host
    }

    static func macBookPC() -> Host {
        var host = Host(id: travelHostID, name: "Travel Mini PC", address: "192.168.1.77")
        host.customSymbol = "airplane"
        host.pairState = .paired
        host.hasStoredCert = true
        host.online = true
        host.latencyMs = 14
        host.lastSeen = Date().addingTimeInterval(-120)
        host.lastRefreshed = Date()
        host.serverState = "SUNSHINE_SERVER_FREE"
        host.serverCodecModeSupport = 0x00000101
        host.serverAppVersion = "Sunshine 0.23.1"
        host.serverHostname = "Mini-PC"
        host.permissionKnown = false
        host.lastConnected = Date().addingTimeInterval(-86400 * 4)
        host.apps = [
            app("20", "Hollow Knight", uuid: "AA2A7E4B-5D6F-4A8B-9C0D-ABCDEF012345", idx: 0),
            app("21", "Hades II", uuid: "AA2A7E4B-5D6F-4A8B-9C0D-ABCDEF012346", idx: 1),
            app("22", "Desktop", uuid: "AA2A7E4B-5D6F-4A8B-9C0D-ABCDEF012347", idx: 2, pinned: true),
        ]
        host.appsLoaded = true
        return host
    }

    static func atticPC() -> Host {
        var host = Host(id: atticStorageHostID, name: "Attic PC", address: "192.168.1.90")
        host.customSymbol = "leaf.fill"
        host.pairState = .unpaired
        host.online = true
        host.latencyMs = 21
        host.lastSeen = Date().addingTimeInterval(-200)
        host.lastRefreshed = Date()
        host.serverState = "SUNSHINE_SERVER_FREE"
        host.serverCodecModeSupport = 0x00000100
        host.serverAppVersion = "Apollo 0.3.2"
        host.permissionKnown = false
        return host
    }

    static func hosts() -> [Host] {
        [studioPC(), salonPC(), macBookPC(), atticPC()]
    }
}
