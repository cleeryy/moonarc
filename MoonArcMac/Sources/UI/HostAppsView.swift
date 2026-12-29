//
//  HostAppsView.swift
//  MoonArc for macOS
//
//  PC detail: header with status/capability badges, app grid, hidden apps and
//  the PC info sheet with Apollo permissions, server commands and clipboard.
//

import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Flow layout

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxX: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxX = max(maxX, x - spacing)
        }
        return CGSize(width: maxX, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Host apps screen

struct HostAppsView: View {
    let host: Host

    @EnvironmentObject private var model: AppModel
    @Environment(\.moonTheme) private var theme
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showHidden = false

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: 132, maximum: 168), spacing: 18, alignment: .top)]
    }

    var body: some View {
        let apps = model.filteredApps(for: host)
        let hidden = host.apps.filter { $0.hidden }
        MoonScroll {
            VStack(alignment: .leading, spacing: 16) {
                header
                chips
                if host.appListPermissionDenied {
                    permissionDeniedBanner
                } else if apps.isEmpty {
                    appsEmptyState
                } else {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 20) {
                        ForEach(Array(apps.enumerated()), id: \.element.id) { index, app in
                            AppTileView(host: host, app: app, index: index, onLaunch: { launch(app) }, onDemo: { demo(app) })
                        }
                    }
                    .padding(.top, 4)
                    if !hidden.isEmpty && model.searchText.trimmed.isEmpty {
                        hiddenSection(hidden)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 14)
            .padding(.bottom, 40)
            .frame(maxWidth: 1120, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                MoonButton(title: model.strings.t("apps.back"), systemImage: "chevron.left", kind: .soft, compact: true) {
                    goBack()
                }
                Spacer()
                MoonButton(title: model.strings.t("apps.demo"), systemImage: "play.rectangle", kind: .soft, compact: true) {
                    demo(nil)
                }
                MoonButton(title: model.strings.t("apps.hostInfo"), systemImage: "info.circle", kind: .soft, compact: true) {
                    model.activeSheet = .hostInfo(host.id)
                }
                MoonButton(title: model.strings.t("apps.refresh"), systemImage: "arrow.clockwise", kind: .soft, compact: true) {
                    Task { await model.refreshHost(host.id) }
                }
            }

            HStack(alignment: .center, spacing: 12) {
                HostAvatarView(host: host, size: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text(host.displayName)
                        .font(.system(size: 26, weight: .bold, design: theme.typography.design))
                        .foregroundStyle(theme.label)
                        .lineLimit(1)
                    Text(verbatim: host.address + ":" + String(host.port) + (host.serverAppVersion.map { " · " + $0 } ?? ""))
                        .font(.system(size: 12, weight: .regular, design: theme.typography.design))
                        .foregroundStyle(theme.secondaryLabel)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if host.isBusy, let running = host.runningApp {
                    MoonButton(title: "\(model.strings.t("apps.resume")) \(running.name)", systemImage: "play.fill", kind: .primary) {
                        launch(running)
                    }
                }
            }
        }
    }

    // MARK: Capability badges

    @ViewBuilder
    private var chips: some View {
        let perms = host.permissions
        FlowLayout(spacing: 6) {
            if host.online {
                Pill(text: host.latencyMs.map { "\(model.strings.t("hosts.online")) · \($0) ms" } ?? model.strings.t("hosts.online"),
                     systemImage: "wifi", tint: theme.success)
            } else {
                Pill(text: model.strings.t("hosts.offline"), systemImage: "moon.zzz.fill", tint: theme.tertiaryLabel)
            }
            if host.pairState == .paired && host.hasStoredCert {
                Pill(text: model.strings.t("hosts.paired"), systemImage: "checkmark.seal.fill", tint: theme.accent)
            } else {
                Pill(text: model.strings.t("hosts.unpaired"), systemImage: "lock.open.fill", tint: theme.warning)
            }
            if host.isBusy {
                Pill(text: model.strings.t("hosts.streaming"), systemImage: "play.fill", tint: theme.accentFill, filled: true)
            }
            if let perms = perms {
                permissionBadge("apps.perm.launch", perms.contains(.launch))
                permissionBadge("apps.perm.list", perms.contains(.list))
                permissionBadge("apps.perm.clipboard", perms.contains(.clipboardRead) || perms.contains(.clipboardSet))
                permissionBadge("apps.perm.commands", perms.contains(.serverCommand))
            } else if host.pairState == .paired {
                Pill(text: model.strings.t("apps.perm.unknown"), systemImage: "questionmark.circle", tint: theme.secondaryLabel)
            }
            if host.virtualDisplayCapable {
                Pill(text: model.strings.t("apps.virtualDisplay") + (host.virtualDisplayReady ? "" : " · \(model.strings.t("apps.virtualDisplay.capable"))"),
                     systemImage: "rectangle.on.rectangle", tint: host.virtualDisplayReady ? theme.accent : theme.warning)
            }
        }
        if host.pairState != .paired || !host.hasStoredCert {
            HStack(spacing: 10) {
                Image(systemName: "lock.open.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.warning)
                Text(model.strings.t("apps.pairFirst"))
                    .font(.system(size: 12.5, weight: .regular, design: theme.typography.design))
                    .foregroundStyle(theme.label)
                Spacer(minLength: 6)
                MoonButton(title: model.strings.t("apps.pair"), systemImage: "link.badge.plus", kind: .primary, compact: true) {
                    model.beginPairing(hostID: host.id)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .surfaceCard(cornerRadius: 10)
        }
    }

    private func permissionBadge(_ key: String, _ granted: Bool) -> some View {
        Pill(text: model.strings.t(key),
             systemImage: granted ? "checkmark" : "xmark",
             tint: granted ? theme.success : theme.tertiaryLabel)
    }

    private var permissionDeniedBanner: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.fill).frame(width: 36, height: 36)
                Image(systemName: "lock.fill").font(.system(size: 15, weight: .medium)).foregroundStyle(theme.warning)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(model.strings.t("apps.permissionDenied"))
                    .font(.system(size: 14, weight: .semibold, design: theme.typography.design))
                    .foregroundStyle(theme.label)
                Text(model.strings.t("apps.permissionDenied.help"))
                    .font(.system(size: 12.5, weight: .regular, design: theme.typography.design))
                    .foregroundStyle(theme.secondaryLabel)
            }
            Spacer()
            MoonButton(title: model.strings.t("apps.refresh"), systemImage: "arrow.clockwise", kind: .soft, compact: true) {
                Task { await model.refreshHost(host.id) }
            }
        }
        .padding(14)
        .surfaceCard(cornerRadius: 12)
    }

    @ViewBuilder
    private var appsEmptyState: some View {
        if !host.online {
            EmptyStateView(systemImage: "moon.zzz", title: model.strings.t("hosts.offline"), message: model.strings.t("hosts.empty.offline.body")) {
                MoonButton(title: model.strings.t("apps.refresh"), systemImage: "arrow.clockwise", kind: .primary) {
                    Task { await model.refreshHost(host.id) }
                }
            }
            .frame(maxWidth: .infinity)
        } else if host.pairState != .paired && !host.hasStoredCert && !host.appsLoaded {
            EmptyStateView(systemImage: "lock.open", title: model.strings.t("apps.empty.title"), message: model.strings.t("apps.pairFirst")) {
                HStack(spacing: 8) {
                    MoonButton(title: model.strings.t("apps.pair"), systemImage: "link.badge.plus", kind: .primary) {
                        model.beginPairing(hostID: host.id)
                    }
                    MoonButton(title: model.strings.t("apps.demo"), systemImage: "play.rectangle", kind: .soft) {
                        demo(nil)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        } else if !host.appsLoaded {
            VStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text(model.strings.t("apps.loading"))
                    .font(.system(size: 12.5, weight: .regular, design: theme.typography.design))
                    .foregroundStyle(theme.secondaryLabel)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 56)
        } else {
            let searching = !model.searchText.trimmed.isEmpty
            EmptyStateView(systemImage: searching ? "magnifyingglass" : "square.grid.2x2",
                           title: searching ? model.strings.t("hosts.empty.search.title") : model.strings.t("apps.empty.title"),
                           message: searching ? model.strings.t("hosts.empty.search.body") : model.strings.t("apps.empty.body")) {
                HStack(spacing: 8) {
                    MoonButton(title: model.strings.t("apps.refresh"), systemImage: "arrow.clockwise", kind: .primary) {
                        Task { await model.refreshHost(host.id) }
                    }
                    MoonButton(title: model.strings.t("apps.demo"), systemImage: "play.rectangle", kind: .soft) {
                        demo(nil)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func hiddenSection(_ hidden: [RemoteApp]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: reduceMotion ? 0.01 : 0.2)) { showHidden.toggle() }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: showHidden ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                    Text(verbatim: model.strings.t("apps.hiddenTitle") + " (\(hidden.count))")
                        .font(.system(size: 12, weight: .semibold, design: theme.typography.design))
                }
                .foregroundStyle(theme.secondaryLabel)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if showHidden {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
                    ForEach(Array(hidden.enumerated()), id: \.element.id) { index, app in
                        AppTileView(host: host, app: app, index: index + 5, dimmed: true, onLaunch: { launch(app) }, onDemo: { demo(app) })
                    }
                }
            }
        }
        .padding(.top, 4)
    }

    // MARK: Actions

    private func goBack() {
        if reduceMotion {
            _ = model.path.popLast()
        } else {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) {
                _ = model.path.popLast()
            }
        }
    }

    private func launch(_ app: RemoteApp) {
        model.launch(hostID: host.id, appID: app.id)
        openWindow(id: StreamWindowID.id)
    }

    private func demo(_ app: RemoteApp?) {
        model.launchDemoStream(hostName: host.displayName, appName: app?.name ?? "\(host.displayName) Demo", hostID: host.id)
        openWindow(id: StreamWindowID.id)
    }
}

// MARK: - App tile

struct AppTileView: View {
    let host: Host
    let app: RemoteApp
    var index: Int = 0
    var dimmed: Bool = false
    let onLaunch: () -> Void
    var onDemo: (() -> Void)? = nil

    @EnvironmentObject private var model: AppModel
    @Environment(\.moonTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    private var isRunning: Bool { host.isRunning(app: app) && !dimmed }

    var body: some View {
        Button(action: onLaunch) {
            VStack(alignment: .leading, spacing: 7) {
                ZStack {
                    AppArtworkView(app: app, index: index, cornerRadius: 16)
                        .frame(height: 100)
                        .scaleEffect(hovering && !reduceMotion ? 1.02 : 1)
                        .shadow(color: Color.black.opacity(hovering ? (theme.isDark ? 0.38 : 0.14) : (theme.isDark ? 0.0 : 0.05)),
                                radius: hovering ? 10 : 4, x: 0, y: hovering ? 5 : 2)

                    if isRunning {
                        HStack {
                            HStack(spacing: 3) {
                                Image(systemName: "play.fill").font(.system(size: 8, weight: .bold))
                                Text(model.strings.t("apps.running"))
                                    .font(.system(size: 10, weight: .semibold, design: theme.typography.design))
                            }
                            .foregroundStyle(theme.onAccent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background(Capsule().fill(theme.accentFill))
                            Spacer()
                        }
                        .padding(7)
                        .frame(maxHeight: .infinity, alignment: .top)
                    }

                    HStack(spacing: 4) {
                        Spacer()
                        if app.kind == .normal && app.hdrSupported {
                            Text("HDR")
                                .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                .tracking(0.4)
                                .foregroundStyle(theme.secondaryLabel)
                        }
                        if app.pinned {
                            Image(systemName: "star.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color(hex: theme.isDark ? 0xFFB340 : 0xB86E00))
                        }
                    }
                    .padding(7)
                    .frame(maxHeight: .infinity, alignment: .top)

                    HStack {
                        Spacer()
                        if app.kind == .remoteInput {
                            tileBadge(text: model.strings.t("apps.remoteInput"), symbol: "keyboard.fill")
                        } else if app.kind == .terminate {
                            tileBadge(text: model.strings.t("apps.terminate"), symbol: "power")
                        } else if hovering {
                            Image(systemName: "play.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(theme.onAccent)
                                .frame(width: 26, height: 26)
                                .background(Circle().fill(theme.accentFill))
                        }
                    }
                    .padding(7)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                }
                .frame(height: 100)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(hovering ? theme.accent.opacity(0.55) : Color.clear, lineWidth: 1.5)
                )
                .opacity(dimmed ? 0.55 : 1)

                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name)
                        .font(.system(size: 13, weight: .medium, design: theme.typography.design))
                        .foregroundStyle(theme.label)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 11, weight: .regular, design: theme.typography.design))
                        .foregroundStyle(isRunning ? theme.accent : theme.secondaryLabel)
                        .lineLimit(1)
                }
                .padding(.horizontal, 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle(scale: 0.97))
        .onHover { value in
            withAnimation(.easeOut(duration: 0.14)) { hovering = value }
        }
        .contextMenu { AppContextMenu(host: host, app: app, onLaunch: onLaunch, onDemo: onDemo) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(app.name), \(subtitle)"))
        .accessibilityHint(Text(model.strings.t(isRunning ? "apps.resume" : "apps.launch")))
    }

    private func tileBadge(text: String, symbol: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol).font(.system(size: 8.5, weight: .semibold))
            Text(text).font(.system(size: 9.5, weight: .semibold, design: theme.typography.design))
        }
        .foregroundStyle(theme.secondaryLabel)
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(Capsule().fill(theme.cardBackground.opacity(0.92)))
        .overlay(Capsule().strokeBorder(theme.cardBorder, lineWidth: 1))
    }

    private var subtitle: String {
        if dimmed { return model.strings.t("apps.hide") }
        if isRunning { return model.strings.t("apps.running") }
        if app.kind == .remoteInput { return model.strings.t("apps.remoteInput") }
        if app.kind == .terminate { return model.strings.t("apps.terminate") }
        if app.lastPlayed != nil {
            return MoonFormat.relative(app.lastPlayed, strings: model.strings)
        }
        return app.hdrSupported ? "\(model.strings.t("apps.game")) · HDR" : model.strings.t("apps.game")
    }
}

// MARK: - App context menu

struct AppContextMenu: View {
    let host: Host
    let app: RemoteApp
    let onLaunch: () -> Void
    var onDemo: (() -> Void)? = nil

    @EnvironmentObject private var model: AppModel

    var body: some View {
        Button(action: onLaunch) {
            Label(launchTitle, systemImage: app.isTerminate ? "power" : (app.isRemoteInput ? "keyboard" : "play.fill"))
        }
        Button {
            model.toggleAppPin(hostID: host.id, appID: app.id)
        } label: {
            Label(model.strings.t(app.pinned ? "apps.unpin" : "apps.pin"), systemImage: app.pinned ? "pin.slash" : "pin")
        }
        if app.kind == .normal {
            Button {
                model.toggleAppHidden(hostID: host.id, appID: app.id)
            } label: {
                Label(model.strings.t(app.hidden ? "apps.unhide" : "apps.hide"), systemImage: app.hidden ? "eye" : "eye.slash")
            }
            Divider()
            Button {
                exportArt()
            } label: {
                Label(model.strings.t("apps.exportArt"), systemImage: "square.and.arrow.up")
            }
            Button {
                model.copyToPasteboard(model.shareText(for: host, app: app))
            } label: {
                Label(model.strings.t("apps.share"), systemImage: "link")
            }
            Button {
                model.copyToPasteboard(ArtLaunchLink.launchURLString(for: host, app: app))
            } label: {
                Label(model.strings.t("apps.copyLaunchLink"), systemImage: "doc.on.doc")
            }
        }
        if let onDemo = onDemo {
            Divider()
            Button(action: onDemo) {
                Label(model.strings.t("apps.demo"), systemImage: "play.rectangle")
            }
        }
    }

    private var launchTitle: String {
        if app.isTerminate { return model.strings.t("apps.terminate") }
        if app.isRemoteInput { return model.strings.t("apps.remoteInput") }
        return model.strings.t(host.isRunning(app: app) ? "apps.resume" : "apps.launch")
    }

    private func exportArt() {
        let content = model.exportArt(for: host, app: app)
        let panel = NSSavePanel()
        panel.title = model.strings.t("apps.exportArt")
        panel.nameFieldStringValue = "\(app.name.replacingOccurrences(of: "/", with: "-")).art"
        panel.allowedContentTypes = [UTType(filenameExtension: "art") ?? .plainText]
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try content.write(to: url, atomically: true, encoding: .utf8)
                model.showToastKey("toast.exported", symbol: "doc.badge.arrow.up")
            } catch {
                model.showToast(error.localizedDescription, symbol: "exclamationmark.triangle.fill")
            }
        }
    }
}

// MARK: - Host info sheet

struct HostInfoSheet: View {
    let host: Host
    @EnvironmentObject private var model: AppModel
    @Environment(\.moonTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    private var strings: Strings { model.strings }
    private var permissions: ApolloPermissions? { host.permissions }

    var body: some View {
        ZStack {
            theme.windowBackground.ignoresSafeArea()
            MoonScroll {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 11) {
                        HostAvatarView(host: host, size: 42)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(host.displayName)
                                .font(.system(size: 17, weight: .semibold, design: theme.typography.design))
                                .foregroundStyle(theme.label)
                            Text(verbatim: host.address + ":" + String(host.port) + " · HTTPS " + String(host.httpsPort))
                                .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                                .foregroundStyle(theme.secondaryLabel)
                        }
                        Spacer()
                        MoonButton(title: strings.t("apps.detail.close"), kind: .soft, compact: true) { dismiss() }
                    }

                    infoCard(title: strings.t("apps.hostInfo"), systemImage: "desktopcomputer") {
                        infoRow(strings.t("hosts.online"), value: host.online ? (host.latencyMs.map { "\($0) ms" } ?? "—") : strings.t("hosts.offline"))
                        infoRow(strings.t("hosts.paired"), value: strings.t(host.pairState == .paired ? "hosts.paired" : "hosts.unpaired"))
                        infoRow(strings.t("settings.about.version"), value: host.serverAppVersion ?? "—")
                        infoRow(strings.t("settings.codec"), value: codecSummary)
                        infoRow("Server ID", value: host.serverID ?? "—", mono: true)
                        if let game = host.runningApp {
                            infoRow(strings.t("apps.running"), value: game.name)
                        }
                        if host.isDemo {
                            Text(strings.t("apps.demoHost.help"))
                                .font(.system(size: 11.5, weight: .regular, design: theme.typography.design))
                                .foregroundStyle(theme.secondaryLabel)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    HStack(spacing: 8) {
                        MoonButton(title: strings.t("hosts.testNetwork"), systemImage: "network", kind: .soft, compact: true) {
                            model.testNetwork(host.id)
                        }
                        MoonButton(title: strings.t("hosts.wake"), systemImage: "power", kind: .soft, compact: true) {
                            model.wakeHost(host.id)
                        }
                        MoonButton(title: strings.t("hosts.copyAddress"), systemImage: "doc.on.doc", kind: .soft, compact: true) {
                            model.copyToPasteboard("\(host.address):\(host.port)")
                        }
                        Spacer()
                    }

                    infoCard(title: strings.t("apps.permissions"), systemImage: "lock.shield") {
                        if let perms = permissions {
                            FlowLayout(spacing: 6) {
                                permissionPill(strings.t("apps.perm.launch"), perms.contains(.launch))
                                permissionPill(strings.t("apps.perm.list"), perms.contains(.list))
                                permissionPill(strings.t("apps.perm.view"), perms.contains(.view))
                                permissionPill(strings.t("apps.perm.clipboard"), perms.contains(.clipboardRead) || perms.contains(.clipboardSet))
                                permissionPill(strings.t("apps.perm.commands"), perms.contains(.serverCommand))
                                permissionPill("Upload", perms.contains(.fileUpload))
                                permissionPill("Download", perms.contains(.fileDownload))
                            }
                            infoRow(strings.t("apps.virtualDisplay"),
                                    value: host.virtualDisplayCapable ? (host.virtualDisplayReady ? strings.t("apps.virtualDisplay.ready") : strings.t("apps.virtualDisplay.capable")) : strings.t("apps.virtualDisplay.none"))
                            Text(String(format: "Permission mask: 0x%08X", host.permissionMask))
                                .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                                .foregroundStyle(theme.secondaryLabel)
                        } else {
                            Text(strings.t("apps.perm.unknown"))
                                .font(.system(size: 12, weight: .regular, design: theme.typography.design))
                                .foregroundStyle(theme.secondaryLabel)
                        }
                    }

                    if let perms = permissions, perms.contains(.serverCommand) {
                        infoCard(title: strings.t("apps.commands"), systemImage: "terminal") {
                            if host.permittedServerCommands.isEmpty {
                                Text(strings.t("apps.commands.empty"))
                                    .font(.system(size: 12, weight: .regular, design: theme.typography.design))
                                    .foregroundStyle(theme.secondaryLabel)
                            } else {
                                FlowLayout(spacing: 6) {
                                    ForEach(Array(host.permittedServerCommands.enumerated()), id: \.offset) { index, command in
                                        MoonButton(title: command, systemImage: "play.fill", kind: .soft, compact: true) {
                                            runCommand(index, name: command)
                                        }
                                        .disabled(!canRunCommands)
                                        .help(canRunCommands ? strings.t("apps.commands.run") : strings.t("apps.commands.needSession"))
                                    }
                                }
                                if !canRunCommands {
                                    Text(strings.t("apps.commands.needSession"))
                                        .font(.system(size: 11.5, weight: .regular, design: theme.typography.design))
                                        .foregroundStyle(theme.secondaryLabel)
                                }
                            }
                        }
                    }

                    infoCard(title: strings.t("apps.clipboard"), systemImage: "doc.on.clipboard") {
                        HStack(spacing: 8) {
                            MoonButton(title: strings.t("apps.clipboard.send"), systemImage: "arrow.up.doc", kind: .soft, compact: true) {
                                Task { await model.sendClipboard(to: host.id) }
                            }
                            .disabled(!clipboardAllowed(set: true))
                            MoonButton(title: strings.t("apps.clipboard.fetch"), systemImage: "arrow.down.doc", kind: .soft, compact: true) {
                                Task { await model.fetchClipboard(from: host.id) }
                            }
                            .disabled(!clipboardAllowed(set: false))
                            Spacer()
                        }
                        if host.pairState != .paired || !host.hasStoredCert {
                            Text(strings.t("apps.pairFirst"))
                                .font(.system(size: 11.5, weight: .regular, design: theme.typography.design))
                                .foregroundStyle(theme.secondaryLabel)
                        } else if let perms = permissions, !(perms.contains(.clipboardRead) || perms.contains(.clipboardSet)) {
                            Text(strings.t("toast.clipboardDenied"))
                                .font(.system(size: 11.5, weight: .regular, design: theme.typography.design))
                                .foregroundStyle(theme.secondaryLabel)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    HStack(spacing: 8) {
                        MoonButton(title: strings.t("hosts.customize"), systemImage: "paintbrush.pointed", kind: .soft, compact: true) {
                            model.activeSheet = .customize(host.id)
                        }
                        if host.pairState == .paired && host.hasStoredCert {
                            MoonButton(title: strings.t("apps.unpair"), systemImage: "link.badge.plus", kind: .danger, compact: true) {
                                model.forgetPairing(host.id)
                                dismiss()
                            }
                        } else if !host.isDemo {
                            MoonButton(title: strings.t("apps.pair"), systemImage: "link.badge.plus", kind: .primary, compact: true) {
                                model.activeSheet = nil
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                    model.beginPairing(hostID: host.id)
                                }
                            }
                        }
                        Spacer()
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 560, height: 680)
    }

    private var canRunCommands: Bool {
        guard let session = model.streamSession, session.request.hostID == host.id else { return false }
        return session.canSendServerCommands
    }

    private var codecSummary: String {
        let mask = host.serverCodecModeSupport
        if mask == 0 { return "—" }
        var parts: [String] = []
        if mask & 0x1 != 0 { parts.append("H.264") }
        if mask & 0x100 != 0 { parts.append("HEVC") }
        if mask & 0x200 != 0 { parts.append("HEVC Main10") }
        if mask & 0x1000 != 0 { parts.append("AV1") }
        return parts.isEmpty ? String(format: "0x%X", mask) : parts.joined(separator: " · ")
    }

    private func clipboardAllowed(set: Bool) -> Bool {
        guard host.pairState == .paired && host.hasStoredCert else { return false }
        guard let perms = permissions else { return true }
        return set ? perms.contains(.clipboardSet) : perms.contains(.clipboardRead)
    }

    private func runCommand(_ index: Int, name: String) {
        if let session = model.streamSession, session.request.hostID == host.id, session.sendServerCommand(index) {
            model.showToast(strings.f("toast.commandSentName", name), symbol: "terminal")
        } else {
            model.showToastKey("apps.commands.needSession", symbol: "terminal")
        }
    }

    private func permissionPill(_ title: String, _ granted: Bool) -> some View {
        Pill(text: title, systemImage: granted ? "checkmark" : "xmark", tint: granted ? theme.success : theme.tertiaryLabel)
    }

    private func infoRow(_ label: String, value: String, mono: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label)
                .font(.system(size: 12, weight: .regular, design: theme.typography.design))
                .foregroundStyle(theme.secondaryLabel)
            Spacer(minLength: 8)
            Text(value)
                .font(mono ? .system(size: 11, weight: .regular, design: .monospaced) : .system(size: 12.5, weight: .medium, design: theme.typography.design))
                .foregroundStyle(theme.label)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    @ViewBuilder
    private func infoCard<Content: View>(title: String, systemImage: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.accent)
                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: theme.typography.design))
                    .foregroundStyle(theme.label)
            }
            content()
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard(cornerRadius: 12)
    }
}
