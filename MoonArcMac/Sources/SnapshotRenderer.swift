//
//  SnapshotRenderer.swift
//  MoonArc for macOS
//
//  Headless snapshot renderers:
//    --capture <dir>  reference screenshots (docs/screenshots)
//    --audit <dir>    extended light/dark QA set (sheets, overlays, narrow, empty)
//  Both use SwiftUI's ImageRenderer at 2x with the real views.
//

import SwiftUI
import AppKit

@MainActor
enum SnapshotRenderer {
    // MARK: Reference captures

    static func capture(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        var light = AppSettings()
        light.language = .en
        light.appearance = .light

        // 1) Library (light)
        let hostsModel = AppModel(demo: false, ephemeral: true, settingsOverride: light, hostsOverride: DemoData.hosts())
        hostsModel.sidebar = .hosts
        render(SnapshotShell(model: hostsModel, route: .hosts),
               size: CGSize(width: 1440, height: 900),
               to: dir.appendingPathComponent("mac-hosts.png"))

        // 2) Apps of the Studio PC (Apollo host)
        let appsModel = AppModel(demo: false, ephemeral: true, settingsOverride: light, hostsOverride: DemoData.hosts())
        appsModel.sidebar = .hosts
        appsModel.path = [DemoData.roseHostID]
        render(SnapshotShell(model: appsModel, route: .apps(DemoData.roseHostID)),
               size: CGSize(width: 1440, height: 900),
               to: dir.appendingPathComponent("mac-apps.png"))

        // 3) Settings (Appearance, light)
        let settingsModel = AppModel(demo: false, ephemeral: true, settingsOverride: light, hostsOverride: DemoData.hosts())
        settingsModel.settingsCategory = .appearance
        render(SnapshotSettingsWindow(model: settingsModel),
               size: CGSize(width: 1120, height: 900),
               to: dir.appendingPathComponent("mac-settings.png"))

        // 4) Demo stream
        let streamModel = AppModel(demo: false, ephemeral: true, settingsOverride: light, hostsOverride: DemoData.hosts())
        let request = StreamRequest(hostID: DemoData.roseHostID, appID: nil, demo: true,
                                    hostName: "Studio PC", appName: "Moonrise Meadow")
        let session = StreamSession(request: request, host: DemoData.studioPC(), settings: light)
        streamModel.activeStream = request
        streamModel.streamSession = session
        session.start()
        session.forceDemoStreaming()
        let darkTheme = MoonTheme(isDark: true, highContrast: false, typography: .rounded, reduceMotion: true)
        render(StreamScreen(session: session)
                .environmentObject(streamModel)
                .environment(\.moonTheme, darkTheme)
                .environment(\.moonStrings, streamModel.strings)
                .frame(width: 1440, height: 810),
               size: CGSize(width: 1440, height: 810),
               to: dir.appendingPathComponent("mac-stream-demo.png"))

        // 5) Library (dark)
        var dark = AppSettings()
        dark.language = .en
        dark.appearance = .dark
        let darkModel = AppModel(demo: false, ephemeral: true, settingsOverride: dark, hostsOverride: DemoData.hosts())
        darkModel.sidebar = .hosts
        render(SnapshotShell(model: darkModel, route: .hosts),
               size: CGSize(width: 1440, height: 900),
               to: dir.appendingPathComponent("mac-dark.png"))

        // 6) Settings (Appearance, dark)
        let darkSettingsModel = AppModel(demo: false, ephemeral: true, settingsOverride: dark, hostsOverride: DemoData.hosts())
        darkSettingsModel.settingsCategory = .appearance
        render(SnapshotSettingsWindow(model: darkSettingsModel),
               size: CGSize(width: 1120, height: 900),
               to: dir.appendingPathComponent("mac-settings-dark.png"))
    }

    // MARK: QA audit set

    static func audit(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        func makeSettings(_ dark: Bool, _ mutate: (inout AppSettings) -> Void = { _ in }) -> AppSettings {
            var s = AppSettings()
            s.language = .en
            s.appearance = dark ? .dark : .light
            mutate(&s)
            return s
        }
        func makeModel(_ dark: Bool, hosts: [Host] = DemoData.hosts(), _ mutate: (inout AppSettings) -> Void = { _ in }) -> AppModel {
            AppModel(demo: false, ephemeral: true, settingsOverride: makeSettings(dark, mutate), hostsOverride: hosts)
        }
        func sheet<V: View>(_ view: V, model: AppModel, theme: MoonTheme, cs: ColorScheme, size: CGSize, _ name: String) {
            render(view
                    .environmentObject(model)
                    .environment(\.moonTheme, theme)
                    .environment(\.moonStrings, model.strings),
                   size: size, to: dir.appendingPathComponent(name), colorScheme: cs)
        }
        func streamShot(_ session: StreamSession, model: AppModel, theme: MoonTheme, size: CGSize, _ name: String) {
            render(StreamScreen(session: session)
                    .environmentObject(model)
                    .environment(\.moonTheme, theme)
                    .environment(\.moonStrings, model.strings)
                    .frame(width: size.width, height: size.height),
                   size: size, to: dir.appendingPathComponent(name), colorScheme: .dark)
        }

        let screen = CGSize(width: 1440, height: 900)
        let narrow = CGSize(width: 940, height: 660)
        let settingsSize = CGSize(width: 1120, height: 900)

        for dark in [false, true] {
            let tag = dark ? "dark" : "light"
            let cs: ColorScheme = dark ? .dark : .light
            let theme = MoonTheme(settings: makeSettings(dark), colorScheme: cs, reduceMotion: true)

            for section in [SidebarSection.hosts, .favorites, .recents] {
                let m = makeModel(dark)
                m.sidebar = section
                render(SnapshotShell(model: m, route: .hosts, size: screen), size: screen,
                       to: dir.appendingPathComponent("audit-\(section.rawValue)-\(tag).png"), colorScheme: cs)
            }

            var offlineHosts = DemoData.hosts()
            offlineHosts[2].online = false
            offlineHosts[2].latencyMs = nil
            let offlineModel = AppModel(demo: false, ephemeral: true, settingsOverride: makeSettings(dark), hostsOverride: offlineHosts)
            render(SnapshotShell(model: offlineModel, route: .hosts, size: screen), size: screen,
                   to: dir.appendingPathComponent("audit-hosts-offline-\(tag).png"), colorScheme: cs)

            let clean = makeModel(dark) { $0.cleanHostCards = true }
            render(SnapshotShell(model: clean, route: .hosts, size: screen), size: screen,
                   to: dir.appendingPathComponent("audit-clean-\(tag).png"), colorScheme: cs)

            let empty = makeModel(dark, hosts: [])
            render(SnapshotShell(model: empty, route: .hosts, size: screen), size: screen,
                   to: dir.appendingPathComponent("audit-empty-\(tag).png"), colorScheme: cs)

            let narrowModel = makeModel(dark)
            narrowModel.sidebar = .hosts
            render(SnapshotShell(model: narrowModel, route: .hosts, size: narrow), size: narrow,
                   to: dir.appendingPathComponent("audit-narrow-hosts-\(tag).png"), colorScheme: cs)

            let apps = makeModel(dark)
            apps.sidebar = .hosts
            apps.path = [DemoData.roseHostID]
            render(SnapshotShell(model: apps, route: .apps(DemoData.roseHostID), size: screen), size: screen,
                   to: dir.appendingPathComponent("audit-apps-\(tag).png"), colorScheme: cs)
            render(SnapshotShell(model: apps, route: .apps(DemoData.roseHostID), size: narrow), size: narrow,
                   to: dir.appendingPathComponent("audit-narrow-apps-\(tag).png"), colorScheme: cs)

            // Unpaired PC apps screen (attic)
            let attic = makeModel(dark)
            attic.path = [DemoData.atticHostID]
            render(SnapshotShell(model: attic, route: .apps(DemoData.atticHostID), size: screen), size: screen,
                   to: dir.appendingPathComponent("audit-apps-unpaired-\(tag).png"), colorScheme: cs)

            for category in SettingsCategory.allCases {
                let sm = makeModel(dark)
                sm.settingsCategory = category
                render(SnapshotSettingsWindow(model: sm, size: settingsSize), size: settingsSize,
                       to: dir.appendingPathComponent("audit-settings-\(category.rawValue)-\(tag).png"), colorScheme: cs)
            }

            let sheetModel = makeModel(dark)
            sheet(AddHostSheet(), model: sheetModel, theme: theme, cs: cs, size: CGSize(width: 580, height: 630), "audit-addhost-\(tag).png")
            sheet(HostInfoSheet(host: DemoData.studioPC()), model: sheetModel, theme: theme, cs: cs, size: CGSize(width: 560, height: 680), "audit-hostinfo-\(tag).png")
            sheet(HostInfoSheet(host: DemoData.atticPC()), model: sheetModel, theme: theme, cs: cs, size: CGSize(width: 560, height: 680), "audit-hostinfo-unpaired-\(tag).png")
            sheet(CustomizeHostSheet(host: DemoData.studioPC()), model: makeModel(dark), theme: theme, cs: cs, size: CGSize(width: 540, height: 560), "audit-customize-\(tag).png")
        }

        // Pairing states (light)
        let pairingTheme = MoonTheme(settings: makeSettings(false), colorScheme: .light, reduceMotion: true)
        let pairingStates: [(String, PairingFlow)] = [
            ("running", PairingFlow(hostID: DemoData.roseHostID, hostName: "Studio PC", pin: "4821", passphrase: nil, phase: .challenge, status: .running)),
            ("otp", PairingFlow(hostID: DemoData.roseHostID, hostName: "Studio PC", pin: "123456", passphrase: "Abcd1234", phase: .certificate, status: .running)),
            ("success", PairingFlow(hostID: DemoData.roseHostID, hostName: "Studio PC", pin: "4821", passphrase: nil, phase: .done, status: .success)),
            ("failed", PairingFlow(hostID: DemoData.roseHostID, hostName: "Studio PC", pin: "4821", passphrase: nil, phase: .certificate, status: .failed, errorKey: "pair.err.pin", errorDetail: "Incorrect PIN"))
        ]
        for (name, flow) in pairingStates {
            let pm = makeModel(false)
            pm.pairing = flow
            pm.activeSheet = .pairing
            sheet(PairingSheet(), model: pm, theme: pairingTheme, cs: .light, size: CGSize(width: 500, height: 610), "audit-pairing-\(name).png")
        }

        // Stream states
        let sm = makeModel(false)
        let darkTheme = MoonTheme(isDark: true, highContrast: false, typography: .rounded, reduceMotion: true)
        let streamSize = CGSize(width: 1200, height: 675)
        let demoRequest = StreamRequest(hostID: DemoData.roseHostID, appID: nil, demo: true, hostName: "Studio PC", appName: "Moonrise Meadow")

        let connecting = StreamSession(request: demoRequest, host: DemoData.studioPC(), settings: sm.settings)
        connecting.start()
        streamShot(connecting, model: sm, theme: darkTheme, size: streamSize, "audit-stream-connecting.png")

        let paused = StreamSession(request: demoRequest, host: DemoData.studioPC(), settings: sm.settings)
        paused.start()
        paused.forceDemoStreaming()
        paused.showOverlay = true
        streamShot(paused, model: sm, theme: darkTheme, size: streamSize, "audit-stream-paused.png")

        let failed = StreamSession(request: demoRequest, host: DemoData.studioPC(), settings: sm.settings)
        failed.start()
        failed.previewPhase(.failed("This PC is not paired with MoonArc yet. Pair it first."))
        streamShot(failed, model: sm, theme: darkTheme, size: streamSize, "audit-stream-failed.png")

        let darkModel = makeModel(true)
        sheet(EmptyStreamView().frame(width: 1000, height: 620), model: darkModel, theme: darkTheme, cs: .dark, size: CGSize(width: 1000, height: 620), "audit-stream-empty.png")
    }

    // MARK: Renderer

    static func render<V: View>(_ view: V, size: CGSize, to url: URL, colorScheme: ColorScheme = .light) {
        let content = view
            .environment(\.colorScheme, colorScheme)
            .environment(\.moonIsSnapshot, true)
            .frame(width: size.width, height: size.height)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        renderer.proposedSize = ProposedViewSize(size)
        renderer.isOpaque = false
        guard let cg = renderer.cgImage else {
            print("snapshot: failed to render \(url.lastPathComponent)")
            fflush(stdout)
            return
        }
        let rep = NSBitmapImageRep(cgImage: cg)
        rep.size = NSSize(width: size.width, height: size.height)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        do {
            try data.write(to: url)
            print("snapshot: wrote \(url.lastPathComponent) (\(cg.width)x\(cg.height), \(data.count) bytes)")
        } catch {
            print("snapshot: write failed for \(url.lastPathComponent): \(error.localizedDescription)")
        }
        fflush(stdout)
    }
}

// MARK: - Snapshot chrome

enum SnapshotRoute: Equatable {
    case hosts
    case apps(UUID)
}

struct TrafficLights: View {
    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(Color(hex: 0xFF5F57)).frame(width: 12, height: 12)
            Circle().fill(Color(hex: 0xFEBC2E)).frame(width: 12, height: 12)
            Circle().fill(Color(hex: 0x28C840)).frame(width: 12, height: 12)
        }
    }
}

struct SnapshotShell: View {
    @ObservedObject var model: AppModel
    let route: SnapshotRoute
    var size: CGSize = CGSize(width: 1440, height: 900)

    private var isDark: Bool { model.settings.appearance == .dark }

    var body: some View {
        let theme = MoonTheme(settings: model.settings, colorScheme: isDark ? .dark : .light, reduceMotion: true)
        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                SidebarView()
                    .frame(width: 216)
                VStack(spacing: 0) {
                    SnapshotToolbar(model: model, theme: theme)
                    ZStack(alignment: .topLeading) {
                        theme.windowBackground
                        if case .apps(let id) = route, let host = model.host(id) {
                            HostAppsView(host: host)
                        } else {
                            HostsHomeView()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            TrafficLights()
                .padding(.leading, 18)
                .padding(.top, 16)
        }
        .frame(width: size.width, height: size.height)
        .background(theme.windowBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.black.opacity(isDark ? 0.55 : 0.14), lineWidth: 1))
        .environmentObject(model)
        .environment(\.moonTheme, theme)
        .environment(\.moonStrings, model.strings)
        .environment(\.colorScheme, isDark ? .dark : .light)
    }
}

struct SnapshotToolbar: View {
    @ObservedObject var model: AppModel
    let theme: MoonTheme

    var body: some View {
        HStack(spacing: 8) {
            Spacer()
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(theme.secondaryLabel)
                Text(model.strings.t("hosts.search"))
                    .font(.system(size: 12.5, weight: .regular, design: theme.typography.design))
                    .foregroundStyle(theme.tertiaryLabel)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .frame(width: 200)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.fill))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(theme.cardBorder, lineWidth: 1))

            Image(systemName: "ellipsis.circle")
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(theme.secondaryLabel)
                .frame(width: 28, height: 24)
        }
        .padding(.horizontal, 20)
        .frame(height: 46)
    }
}

struct SnapshotSettingsWindow: View {
    @ObservedObject var model: AppModel
    var size: CGSize = CGSize(width: 1120, height: 900)

    private var isDark: Bool { model.settings.appearance == .dark }

    var body: some View {
        let theme = MoonTheme(settings: model.settings, colorScheme: isDark ? .dark : .light, reduceMotion: true)
        VStack(spacing: 0) {
            ZStack {
                theme.windowBackground
                HStack {
                    TrafficLights()
                    Spacer()
                    Text(model.strings.t("settings.title"))
                        .font(.system(size: 13, weight: .semibold, design: theme.typography.design))
                        .foregroundStyle(theme.label)
                    Spacer()
                    Color.clear.frame(width: 52, height: 1)
                }
                .padding(.horizontal, 14)
            }
            .frame(height: 40)
            Rectangle().fill(theme.separator).frame(height: 1)
            SettingsView()
                .environmentObject(model)
                .environment(\.moonTheme, theme)
                .environment(\.moonStrings, model.strings)
                .frame(width: size.width, height: size.height - 41)
        }
        .frame(width: size.width, height: size.height)
        .background(theme.windowBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.black.opacity(isDark ? 0.55 : 0.14), lineWidth: 1))
        .environment(\.colorScheme, isDark ? .dark : .light)
        .environment(\.moonIsSnapshot, true)
    }
}
