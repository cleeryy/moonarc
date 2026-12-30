//
//  HostCard.swift
//  MoonArc for macOS
//
//  PC cards for the library grid: avatar in its arc ring, name, one status
//  line and one "last played / next step" line. Also the compact "Clean
//  Cards" variant and the context menu.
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    private var lifted: Bool { hovering && !snapshot }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: clean ? 14 : 16, style: .continuous)
        Button(action: onOpen) {
            Group {
                if clean { cleanContent } else { richContent }
            }
            .padding(clean ? 12 : 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(theme.cardBackground))
            .overlay(shape.strokeBorder(lifted ? theme.label.opacity(0.26) : theme.cardBorder, lineWidth: 1))
            .shadow(color: theme.cardShadow, radius: lifted ? 12 : 4, x: 0, y: lifted ? 5 : 1.5)
            .scaleEffect(lifted && !reduceMotion ? 1.012 : 1)
            .contentShape(shape)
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

    // MARK: Status line

    private var statusWord: String {
        strings.t(host.online ? "hosts.online" : "hosts.offline")
    }

    private var statusColor: Color {
        host.online ? theme.success : theme.secondaryLabel
    }

    /// One status word in its colour, then the latency as a plain number.
    private var statusLine: some View {
        HStack(spacing: 6) {
            Text(statusWord)
                .font(.system(size: 12, weight: .medium, design: theme.typography.design))
                .foregroundStyle(statusColor)
            if host.online, let latency = host.latencyMs {
                Text(verbatim: "\(latency) ms")
                    .font(.system(size: 12, weight: .regular, design: theme.typography.design))
                    .monospacedDigit()
                    .foregroundStyle(theme.secondaryLabel)
            }
        }
        .lineLimit(1)
    }

    private var streamingPill: some View {
        Pill(text: strings.t("hosts.streaming"), systemImage: "play.fill", tint: theme.accentFill, filled: true)
    }

    // MARK: Rich card

    private var richContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                RingedHostAvatar(host: host, size: 52)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(host.displayName)
                            .font(.system(size: 16, weight: .semibold, design: theme.typography.design))
                            .foregroundStyle(theme.label)
                            .lineLimit(1)
                        if host.isDefault {
                            Text(strings.t("hosts.defaultBadge"))
                                .font(.system(size: 11, weight: .medium, design: theme.typography.design))
                                .foregroundStyle(theme.secondaryLabel)
                                .fixedSize()
                                .accessibilityLabel(Text(strings.t("hosts.defaultBadge")))
                        }
                    }
                    statusLine
                }
                Spacer(minLength: 4)
                if host.online && host.isBusy {
                    streamingPill
                }
                FavoriteButton(isOn: host.favorite, size: 13) {
                    model.toggleFavorite(host.id)
                }
                .accessibilityLabel(Text(strings.t(host.favorite ? "hosts.removeFavorite" : "hosts.addFavorite")))
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(middleTitle)
                    .font(.system(size: 13, weight: .medium, design: theme.typography.design))
                    .foregroundStyle(nextStepIsQuiet ? theme.secondaryLabel : theme.label)
                    .lineLimit(1)
                if !middleSubtitle.isEmpty {
                    Text(middleSubtitle)
                        .font(.system(size: 12, weight: .regular, design: theme.typography.design))
                        .foregroundStyle(theme.secondaryLabel)
                        .lineLimit(1)
                        .layoutPriority(1)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 12) {
                Text(appCountText)
                if host.permissionKnown || host.virtualDisplayCapable {
                    Text(strings.t("hosts.status.apollo"))
                }
                if host.virtualDisplayCapable {
                    Text(strings.t("apps.virtualDisplay"))
                }
                Spacer(minLength: 0)
                if host.pinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(theme.tertiaryLabel)
                }
            }
            .font(.system(size: 11.5, weight: .regular, design: theme.typography.design))
            .foregroundStyle(theme.secondaryLabel)
            .lineLimit(1)
        }
    }

    /// True when the second line is a hint rather than a title the user played.
    private var nextStepIsQuiet: Bool {
        if host.isBusy { return false }
        return host.lastPlayedApp == nil
    }

    /// What was last played, or what to do next.
    private var middleTitle: String {
        if host.isBusy {
            return host.runningApp?.name ?? strings.t("hosts.streaming")
        }
        if let last = host.lastPlayedApp { return last.name }
        if !host.online {
            return host.serverMac != nil ? strings.t("hosts.wake") : strings.t("hosts.noRecent")
        }
        if host.pairState == .unpaired { return strings.t("hosts.pairPrompt") }
        return strings.t("hosts.noRecent")
    }

    private var middleSubtitle: String {
        if host.isBusy {
            return strings.f("hosts.sessionStarted", MoonFormat.relative(host.lastConnected, strings: strings))
        }
        if let last = host.lastPlayedApp {
            return MoonFormat.relative(last.lastPlayed, strings: strings)
        }
        return ""
    }

    private var appCountText: String {
        let count = host.apps.filter { !$0.hidden && $0.kind == .normal }.count
        return count == 1 ? strings.t("hosts.appCount.one") : strings.f("hosts.appCount", count)
    }

    private var accessibilitySummary: String {
        let latency = host.online ? (host.latencyMs.map { ", \($0) ms" } ?? "") : ""
        return "\(host.displayName), \(statusWord)\(latency), \(host.isBusy ? strings.t("hosts.streaming") : middleTitle)"
    }

    // MARK: Clean card

    private var cleanContent: some View {
        HStack(spacing: 11) {
            RingedHostAvatar(host: host, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(host.displayName)
                    .font(.system(size: 14, weight: .semibold, design: theme.typography.design))
                    .foregroundStyle(theme.label)
                    .lineLimit(1)
                if host.online && host.isBusy, let running = host.runningApp {
                    Text(running.name)
                        .font(.system(size: 12, weight: .regular, design: theme.typography.design))
                        .foregroundStyle(theme.secondaryLabel)
                        .lineLimit(1)
                } else {
                    statusLine
                }
            }
            Spacer(minLength: 4)
            if host.online && host.isBusy {
                streamingPill
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(theme.tertiaryLabel)
        }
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
