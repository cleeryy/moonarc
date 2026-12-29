//
//  HostCard.swift
//  MoonArc for macOS
//
//  PC cards for the library grid: a standard card and the compact
//  "Clean Cards" variant, plus their context menu.
//

import SwiftUI

extension Host {
    var runningApp: RemoteApp? {
        guard isBusy else { return nil }
        if let uuid = runningAppUUID, let match = apps.first(where: { $0.uuid?.lowercased() == uuid }) {
            return match
        }
        let token = (currentGame ?? "").lowercased()
        if token.isEmpty || token == "0" { return nil }
        if let match = apps.first(where: { $0.name.lowercased() == token || $0.appID == token }) {
            return match
        }
        return RemoteApp(id: "running", appID: "0", name: currentGame ?? "")
    }

    var lastPlayedApp: RemoteApp? {
        apps.filter { $0.lastPlayed != nil && $0.kind == .normal }
            .max { ($0.lastPlayed ?? .distantPast) < ($1.lastPlayed ?? .distantPast) }
    }
}

struct HostCardView: View {
    let host: Host
    var clean: Bool = false
    let onOpen: () -> Void

    @EnvironmentObject private var model: AppModel
    @Environment(\.moonTheme) private var theme
    @Environment(\.moonIsSnapshot) private var snapshot
    @State private var hovering = false

    var body: some View {
        Button(action: onOpen) {
            Group {
                if clean { cleanContent } else { richContent }
            }
            .padding(clean ? 12 : 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(theme.cardBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(hovering && !snapshot ? theme.fill.opacity(0.5) : Color.clear)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(hovering ? theme.accent.opacity(0.55) : theme.cardBorder, lineWidth: 1)
            )
            .shadow(color: theme.cardShadow, radius: hovering && !snapshot ? 8 : 4, x: 0, y: hovering && !snapshot ? 3 : 1.5)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle(scale: 0.99))
        .onHover { value in
            withAnimation(.easeOut(duration: 0.14)) { hovering = value }
        }
        .contextMenu { HostContextMenu(host: host) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(accessibilitySummary))
        .accessibilityHint(Text(model.strings.t("hosts.open")))
    }

    private var strings: Strings { model.strings }

    // MARK: Rich card

    private var richContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                HostAvatarView(host: host, size: 40)
                    .overlay(alignment: .bottomTrailing) {
                        Circle()
                            .fill(host.online ? theme.success : theme.tertiaryLabel)
                            .frame(width: 10, height: 10)
                            .overlay(Circle().strokeBorder(theme.cardBackground, lineWidth: 2))
                            .offset(x: 3, y: 3)
                    }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(host.displayName)
                            .font(.system(size: 15, weight: .semibold, design: theme.typography.design))
                            .foregroundStyle(theme.label)
                            .lineLimit(1)
                        if host.isDefault {
                            HStack(spacing: 3) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(theme.accent)
                                Text(strings.t("hosts.defaultBadge"))
                                    .font(.system(size: 11, weight: .medium, design: theme.typography.design))
                                    .foregroundStyle(theme.secondaryLabel)
                            }
                            .fixedSize()
                            .accessibilityLabel(Text(strings.t("hosts.defaultBadge")))
                        }
                    }
                    Text(verbatim: "\(host.address):\(host.port)")
                        .font(.system(size: 11.5, weight: .regular, design: theme.typography.design))
                        .monospacedDigit()
                        .foregroundStyle(theme.secondaryLabel)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 6) {
                    FavoriteButton(isOn: host.favorite, size: 13) {
                        model.toggleFavorite(host.id)
                    }
                    .accessibilityLabel(Text(strings.t(host.favorite ? "hosts.removeFavorite" : "hosts.addFavorite")))
                    statusPill
                }
            }

            HStack(spacing: 8) {
                Image(systemName: middleSymbol)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(host.isBusy ? theme.accent : theme.secondaryLabel)
                    .frame(width: 16)
                VStack(alignment: .leading, spacing: 1) {
                    Text(middleTitle)
                        .font(.system(size: 12.5, weight: .medium, design: theme.typography.design))
                        .foregroundStyle(theme.label)
                        .lineLimit(1)
                    if !middleSubtitle.isEmpty {
                        Text(middleSubtitle)
                            .font(.system(size: 11.5, weight: .regular, design: theme.typography.design))
                            .foregroundStyle(theme.secondaryLabel)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if host.online, let latency = host.latencyMs {
                    HStack(spacing: 4) {
                        Image(systemName: "wifi")
                            .font(.system(size: 9.5, weight: .medium))
                        Text(verbatim: "\(latency) ms")
                            .font(.system(size: 11, weight: .regular, design: .monospaced))
                    }
                    .foregroundStyle(theme.secondaryLabel)
                }
            }

            HStack(spacing: 6) {
                Text(appCountText)
                if host.permissionKnown || host.virtualDisplayCapable {
                    Text("·")
                    Text(strings.t("hosts.status.apollo"))
                }
                if host.virtualDisplayCapable {
                    Text("·")
                    Text(strings.t("apps.virtualDisplay"))
                }
                Spacer(minLength: 0)
                if host.pinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(theme.tertiaryLabel)
                }
            }
            .font(.system(size: 11.5, weight: .regular, design: theme.typography.design))
            .foregroundStyle(theme.secondaryLabel)
            .lineLimit(1)
        }
    }

    @ViewBuilder private var statusPill: some View {
        if !host.online {
            Pill(text: strings.t("hosts.offline"), systemImage: "moon.zzz.fill", tint: theme.tertiaryLabel)
        } else if host.isBusy {
            Pill(text: strings.t("hosts.streaming"), systemImage: "play.fill", tint: theme.accentFill, filled: true)
        } else {
            Pill(text: strings.t("hosts.online"), systemImage: "circle.fill", tint: theme.success)
        }
    }

    private var middleSymbol: String {
        if host.isBusy { return "play.fill" }
        if !host.online { return "moon.zzz.fill" }
        if host.lastPlayedApp != nil { return "gamecontroller" }
        return host.pairState == .unpaired ? "lock.open" : "checkmark.circle"
    }

    private var middleTitle: String {
        if host.isBusy {
            return host.runningApp?.name ?? strings.t("hosts.streaming")
        }
        if !host.online {
            if let last = host.lastPlayedApp { return strings.f("hosts.lastPlayed", last.name) }
            return strings.t("hosts.offline")
        }
        if host.pairState == .unpaired { return strings.t("hosts.unpaired") }
        if let last = host.lastPlayedApp {
            return strings.f("hosts.lastPlayed", last.name)
        }
        return strings.t("hosts.noRecent")
    }

    private var middleSubtitle: String {
        if host.isBusy {
            return strings.f("hosts.sessionStarted", MoonFormat.relative(host.lastConnected, strings: strings))
        }
        if !host.online {
            if let last = host.lastPlayedApp { return MoonFormat.relative(last.lastPlayed, strings: strings) }
            return host.serverMac != nil ? strings.t("hosts.wake") : ""
        }
        if host.pairState == .unpaired { return strings.t("hosts.notPairedHint") }
        if let last = host.lastPlayedApp {
            return MoonFormat.relative(last.lastPlayed, strings: strings)
        }
        return strings.t("hosts.ready")
    }

    private var appCountText: String {
        let count = host.apps.filter { !$0.hidden && $0.kind == .normal }.count
        return count == 1 ? strings.t("hosts.appCount.one") : strings.f("hosts.appCount", count)
    }

    private var accessibilitySummary: String {
        "\(host.displayName), \(host.online ? strings.t("hosts.online") : strings.t("hosts.offline")), \(host.isBusy ? strings.t("hosts.streaming") : middleTitle)"
    }

    // MARK: Clean card

    private var cleanContent: some View {
        HStack(spacing: 10) {
            HostAvatarView(host: host, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(host.displayName)
                    .font(.system(size: 14, weight: .semibold, design: theme.typography.design))
                    .foregroundStyle(theme.label)
                    .lineLimit(1)
                Text(cleanSubtitle)
                    .font(.system(size: 11.5, weight: .regular, design: theme.typography.design))
                    .foregroundStyle(theme.secondaryLabel)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if host.online && host.isBusy {
                Pill(text: strings.t("hosts.streaming"), systemImage: "play.fill", tint: theme.accentFill, filled: true)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(theme.tertiaryLabel)
        }
    }

    private var cleanSubtitle: String {
        if !host.online { return strings.t("hosts.offline") }
        if host.isBusy, let running = host.runningApp { return running.name }
        if let latency = host.latencyMs { return "\(strings.t("hosts.online")) · \(latency) ms" }
        return strings.t("hosts.online")
    }
}

// MARK: - Context menu

struct HostContextMenu: View {
    let host: Host
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Button {
            model.activeSheet = .customize(host.id)
        } label: {
            Label(model.strings.t("hosts.customize"), systemImage: "paintbrush.pointed")
        }
        Button {
            model.togglePinned(host.id)
        } label: {
            Label(model.strings.t(host.pinned ? "hosts.unpin" : "hosts.pin"), systemImage: host.pinned ? "pin.slash" : "pin")
        }
        Button {
            model.toggleFavorite(host.id)
        } label: {
            Label(model.strings.t(host.favorite ? "hosts.removeFavorite" : "hosts.addFavorite"), systemImage: host.favorite ? "star.slash" : "star")
        }
        Button {
            model.setDefaultHost(host.id)
        } label: {
            Label(model.strings.t("hosts.setDefault"), systemImage: "checkmark.circle")
        }
        .disabled(host.isDefault)
        Divider()
        Button {
            Task { await model.refreshHost(host.id) }
        } label: {
            Label(model.strings.t("hosts.reconnect"), systemImage: "arrow.clockwise")
        }
        Button {
            model.testNetwork(host.id)
        } label: {
            Label(model.strings.t("hosts.testNetwork"), systemImage: "network")
        }
        Button {
            model.wakeHost(host.id)
        } label: {
            Label(model.strings.t("hosts.wake"), systemImage: "power")
        }
        Button {
            model.copyToPasteboard("\(host.address):\(host.port)")
        } label: {
            Label(model.strings.t("hosts.copyAddress"), systemImage: "doc.on.doc")
        }
        Button {
            let encoded = host.displayName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            model.copyToPasteboard("art://\(host.address):\(host.port)?name=\(encoded)")
        } label: {
            Label(model.strings.t("hosts.copyPairLink"), systemImage: "link")
        }
        Divider()
        Button(role: .destructive) {
            model.hostPendingRemoval = host.id
        } label: {
            Label(model.strings.t("hosts.remove"), systemImage: "trash")
        }
    }
}
