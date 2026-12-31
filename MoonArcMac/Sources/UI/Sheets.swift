//
//  Sheets.swift
//  MoonArc for macOS
//
//  Add PC (network discovery, manual address, pairing links, .art import),
//  pairing (PIN / one-time code) and PC customization.
//

import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Text field

struct MoonField: View {
    let placeholder: String
    @Binding var text: String
    var systemImage: String? = nil
    var mono: Bool = false

    @Environment(\.moonTheme) private var theme
    @Environment(\.moonIsSnapshot) private var snapshot
    @FocusState private var focused: Bool

    private var fieldFont: Font {
        mono ? .system(size: 12.5, weight: .regular, design: .monospaced)
             : .system(size: 13, weight: .regular, design: theme.typography.design)
    }

    var body: some View {
        HStack(spacing: 7) {
            if let symbol = systemImage {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(focused ? theme.accent : theme.secondaryLabel)
                    .frame(width: 16)
            }
            if snapshot {
                // TextField is AppKit-backed and does not draw inside ImageRenderer.
                Text(text.isEmpty ? placeholder : text)
                    .font(fieldFont)
                    .foregroundStyle(text.isEmpty ? theme.secondaryLabel : theme.label)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField(placeholder, text: $text)
                    .textFieldStyle(.plain)
                    .font(fieldFont)
                    .foregroundStyle(theme.label)
                    .focused($focused)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(theme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(focused ? theme.accent : theme.cardBorder, lineWidth: focused ? 2 : 1)
        )
    }
}

// MARK: - Add PC sheet

struct AddHostSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.moonTheme) private var theme
    @Environment(\.moonIsSnapshot) private var snapshot
    @Environment(\.dismiss) private var dismiss

    @State private var address = ""
    @State private var port = "47989"
    @State private var name = ""
    @State private var artLink = ""
    @State private var errorKey: String?
    @State private var busy = false

    private var strings: Strings { model.strings }

    var body: some View {
        ZStack {
            theme.windowBackground.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                header
                MoonScroll {
                    VStack(alignment: .leading, spacing: 14) {
                        discoveredSection
                        manualSection
                        linkSection
                        if let key = errorKey {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5, weight: .medium))
                                Text(strings.t(key))
                                    .font(.system(size: 12, weight: .medium, design: theme.typography.design))
                            }
                            .foregroundStyle(theme.danger)
                        }
                    }
                }
                footer
            }
            .padding(20)
        }
        .frame(width: 580, height: 630)
        .onAppear {
            if model.settings.autoDiscover && !model.demoSession && model.discovery.discovered.isEmpty {
                model.startDiscovery()
            }
        }
        .onExitCommand { dismissSheet() }
    }

    private func dismissSheet() {
        if model.activeSheet == .addHost { model.activeSheet = nil }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(strings.t("add.title"))
                    .font(.system(size: 17, weight: .semibold, design: theme.typography.design))
                    .foregroundStyle(theme.label)
                Text(strings.t("add.subtitle"))
                    .font(.system(size: 12.5, weight: .regular, design: theme.typography.design))
                    .foregroundStyle(theme.secondaryLabel)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            MoonIconButton(systemName: "xmark", hint: strings.t("add.close")) { dismissSheet() }
        }
    }

    private var discoveredSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            sectionTitle(strings.t("add.discovered"))
            let items = model.discovery.discovered
            if items.isEmpty {
                HStack(spacing: 9) {
                    if model.discovery.isSearching {
                        if snapshot {
                            Image(systemName: "wifi")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(theme.secondaryLabel)
                        } else {
                            ProgressView().controlSize(.small)
                        }
                        Text(strings.t("add.discovering"))
                            .font(.system(size: 12.5, weight: .regular, design: theme.typography.design))
                            .foregroundStyle(theme.secondaryLabel)
                    } else {
                        Text(strings.t("add.noDiscovered"))
                            .font(.system(size: 12.5, weight: .regular, design: theme.typography.design))
                            .foregroundStyle(theme.secondaryLabel)
                    }
                    Spacer()
                    MoonButton(title: strings.t("add.demo"), systemImage: "plus.app", kind: .soft, compact: true) {
                        model.addDemoHosts()
                        model.activeSheet = nil
                    }
                }
                .padding(12)
                .surfaceCard(cornerRadius: 10)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(items.prefix(4).enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            Rectangle().fill(theme.separator).frame(height: 1).padding(.leading, 44)
                        }
                        HStack(spacing: 9) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.fill).frame(width: 28, height: 28)
                                Image(systemName: "desktopcomputer")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(theme.label)
                            }
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.name)
                                    .font(.system(size: 13, weight: .medium, design: theme.typography.design))
                                    .foregroundStyle(theme.label)
                                Text(item.resolving ? strings.t("add.discovering") : "\(item.address ?? "—")\(item.port.map { ":\($0)" } ?? "")")
                                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                                    .foregroundStyle(theme.secondaryLabel)
                            }
                            Spacer()
                            if item.resolving {
                                if snapshot {
                                    Image(systemName: "ellipsis").foregroundStyle(theme.secondaryLabel)
                                } else {
                                    ProgressView().controlSize(.small)
                                }
                            } else if let addr = item.address {
                                MoonButton(title: strings.t("hosts.add"), systemImage: "plus", kind: .soft, compact: true) {
                                    submit(address: addr, port: item.port ?? 47989, name: item.name, link: "")
                                }
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                    }
                }
                .surfaceCard(cornerRadius: 10)
            }
        }
    }

    private var manualSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            sectionTitle(strings.t("add.manual"))
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    MoonField(placeholder: strings.t("add.address"), text: $address, systemImage: "globe")
                    MoonField(placeholder: strings.t("add.port"), text: $port, mono: true)
                        .frame(width: 104)
                }
                MoonField(placeholder: strings.t("add.name"), text: $name, systemImage: "tag")
            }
            .padding(12)
            .surfaceCard(cornerRadius: 10)
        }
    }

    private var linkSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            sectionTitle(strings.t("add.link"))
            VStack(spacing: 8) {
                MoonField(placeholder: strings.t("add.link.placeholder"), text: $artLink, mono: true)
                HStack {
                    MoonButton(title: strings.t("add.importArt"), systemImage: "doc.badge.plus", kind: .soft, compact: true) {
                        importArtFile()
                    }
                    Spacer()
                }
            }
            .padding(12)
            .surfaceCard(cornerRadius: 10)
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5, weight: .semibold, design: theme.typography.design))
            .foregroundStyle(theme.secondaryLabel)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if busy {
                ProgressView().controlSize(.small)
            }
            Spacer()
            MoonButton(title: strings.t("add.cancel"), kind: .soft) { dismissSheet() }
            MoonButton(title: strings.t(artLink.trimmed.isEmpty ? "add.connect" : "add.pairAndAdd"),
                       systemImage: artLink.trimmed.isEmpty ? "plus" : "link.badge.plus",
                       kind: .primary) {
                let trimmedLink = artLink.trimmed
                if !trimmedLink.isEmpty {
                    submit(address: "", port: 47989, name: name, link: trimmedLink)
                } else {
                    submit(address: address, port: Int(port.trimmed) ?? 47989, name: name, link: "")
                }
            }
            .disabled(busy || (address.trimmed.isEmpty && artLink.trimmed.isEmpty))
        }
    }

    // MARK: Actions

    private func submit(address: String, port: Int, name: String, link: String) {
        guard !busy else { return }
        errorKey = nil
        busy = true
        Task {
            let result = await model.addHostFromSheet(address: address, port: port, name: name, artLinkText: link)
            busy = false
            if let key = result.errorKey {
                errorKey = key
                return
            }
            if model.activeSheet == .pairing {
                return // sheet content switches to the pairing flow
            }
            if let hostID = result.hostID, let host = model.host(hostID) {
                if result.duplicate {
                    errorKey = "add.exists"
                    model.path = [hostID]
                    model.activeSheet = nil
                } else {
                    model.activeSheet = nil
                    model.showToast(strings.f("add.added", host.displayName), symbol: "checkmark.circle.fill")
                    if host.online {
                        model.sidebar = .hosts
                        model.path = [hostID]
                    }
                }
            } else {
                model.activeSheet = nil
            }
        }
    }

    private func importArtFile() {
        let panel = NSOpenPanel()
        panel.title = strings.t("add.importArt")
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        var types: [UTType] = [.plainText]
        if let art = UTType(filenameExtension: "art") { types.insert(art, at: 0) }
        panel.allowedContentTypes = types
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = try? Data(contentsOf: url) else {
            errorKey = "linkErr.binary"
            return
        }
        let launch = ArtLaunchLink.parseFileData(data)
        if launch.isValid {
            model.activeSheet = nil
            model.handleArtLaunch(launch)
            return
        }
        if let text = String(data: data, encoding: .utf8), ArtPairLink.parse(text).isValid {
            artLink = text.trimmed
            errorKey = nil
            return
        }
        if let error = launch.error {
            errorKey = error.messageKey
        }
    }
}

// MARK: - Pairing sheet

struct PairingSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.moonTheme) private var theme
    @Environment(\.moonIsSnapshot) private var snapshot

    private let phases: [PairingPhase] = [.serverinfo, .certificate, .challenge, .secret, .finalizing]

    var body: some View {
        ZStack {
            theme.windowBackground.ignoresSafeArea()
            if let flow = model.pairing {
                content(flow)
            } else {
                ProgressView().controlSize(.regular).padding(60)
            }
        }
        .frame(width: 500, height: 610)
        .onExitCommand { model.cancelPairing() }
    }

    private func phaseIndex(_ phase: PairingPhase) -> Int {
        switch phase {
        case .preparing: return -1
        case .serverinfo: return 0
        case .certificate: return 1
        case .challenge: return 2
        case .secret: return 3
        case .finalizing: return 4
        case .done: return phases.count
        }
    }

    private func phaseTitle(_ phase: PairingPhase) -> String {
        model.strings.t("pair.phase.\(phase.rawValue)")
    }

    @ViewBuilder
    private func content(_ flow: PairingFlow) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.fill).frame(width: 38, height: 38)
                    Image(systemName: flow.status == .success ? "checkmark.seal.fill" : "link.badge.plus")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(flow.status == .success ? theme.success : theme.accent)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.strings.f("pair.title", flow.hostName))
                        .font(.system(size: 17, weight: .semibold, design: theme.typography.design))
                        .foregroundStyle(theme.label)
                        .lineLimit(2)
                    Text(model.strings.t("pair.subtitle"))
                        .font(.system(size: 12, weight: .regular, design: theme.typography.design))
                        .foregroundStyle(theme.secondaryLabel)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                if flow.isOTP {
                    Pill(text: model.strings.t("pair.otpBadge"), systemImage: "key.fill", tint: theme.accent)
                        .padding(.top, 3)
                }
            }

            // PIN tiles
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                ForEach(Array(flow.pin.enumerated()), id: \.offset) { _, digit in
                    let success = flow.status == .success
                    Text(String(digit))
                        .font(.system(size: 28, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(success ? theme.success : theme.label)
                        .frame(width: 48, height: 58)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(success ? theme.success.opacity(0.10) : theme.cardBackground)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(success ? theme.success : theme.cardBorder, lineWidth: 1)
                        )
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(model.strings.t("pair.pin") + ": " + flow.pin.map(String.init).joined(separator: " ")))

            // Phase checklist
            VStack(alignment: .leading, spacing: 9) {
                ForEach(Array(phases.enumerated()), id: \.offset) { index, phase in
                    let current = phaseIndex(flow.phase)
                    let state: PhaseState = flow.status == .success ? .done : (index < current ? .done : (index == current ? (flow.status == .failed ? .failed : .active) : .pending))
                    HStack(spacing: 8) {
                        Group {
                            switch state {
                            case .done:
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(theme.success)
                            case .active:
                                if snapshot {
                                    Image(systemName: "circle.dotted").foregroundStyle(theme.accent)
                                } else {
                                    ProgressView().controlSize(.mini)
                                }
                            case .failed:
                                Image(systemName: "xmark.circle.fill").foregroundStyle(theme.danger)
                            case .pending:
                                Image(systemName: "circle").foregroundStyle(theme.tertiaryLabel)
                            }
                        }
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 18, height: 18)
                        Text(phaseTitle(phase))
                            .font(.system(size: 12.5, weight: state == .active ? .semibold : .regular, design: theme.typography.design))
                            .foregroundStyle(state == .pending ? theme.tertiaryLabel : (state == .failed ? theme.danger : theme.label))
                        Spacer()
                        if state == .active {
                            Text(model.strings.t("pair.waiting"))
                                .font(.system(size: 11.5, weight: .regular, design: theme.typography.design))
                                .foregroundStyle(theme.secondaryLabel)
                        }
                    }
                }
            }
            .padding(12)
            .surfaceCard(cornerRadius: 10)

            if flow.status == .success {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(theme.success)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(model.strings.t("pair.success"))
                            .font(.system(size: 13, weight: .semibold, design: theme.typography.design))
                            .foregroundStyle(theme.label)
                        Text(model.strings.t("pair.success.body"))
                            .font(.system(size: 12, weight: .regular, design: theme.typography.design))
                            .foregroundStyle(theme.secondaryLabel)
                    }
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.success.opacity(0.10)))
            } else if flow.status == .failed {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 12, weight: .medium))
                        Text(model.strings.t(flow.errorKey ?? "pair.err.failed"))
                            .font(.system(size: 13, weight: .semibold, design: theme.typography.design))
                    }
                    .foregroundStyle(theme.danger)
                    if let detail = flow.errorDetail?.nonEmptyTrimmed {
                        Text(detail)
                            .font(.system(size: 11.5, weight: .regular, design: theme.typography.design))
                            .foregroundStyle(theme.secondaryLabel)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.danger.opacity(0.10)))
            }

            Spacer(minLength: 0)
            footer(flow)
        }
        .padding(20)
    }

    private enum PhaseState { case pending, active, done, failed }

    @ViewBuilder
    private func footer(_ flow: PairingFlow) -> some View {
        HStack(spacing: 8) {
            switch flow.status {
            case .running:
                Spacer()
                MoonButton(title: model.strings.t("add.cancel"), kind: .soft) {
                    model.cancelPairing()
                }
            case .success:
                Spacer()
                MoonButton(title: model.strings.t("common.done"), kind: .soft) {
                    model.completePairing(openApps: false)
                }
                MoonButton(title: model.strings.t("hosts.open"), systemImage: "arrow.right", kind: .primary) {
                    model.completePairing(openApps: true)
                }
            case .failed:
                Spacer()
                MoonButton(title: model.strings.t("add.close"), kind: .soft) {
                    model.cancelPairing()
                }
                MoonButton(title: model.strings.t("pair.retry"), systemImage: "arrow.clockwise", kind: .primary) {
                    let hostID = flow.hostID
                    let pass = flow.passphrase
                    let pin = flow.isOTP ? flow.pin : nil
                    model.beginPairing(hostID: hostID, pin: pin, passphrase: pass)
                }
            case .cancelled:
                Spacer()
                MoonButton(title: model.strings.t("add.close"), kind: .soft) {
                    model.cancelPairing()
                }
            }
        }
    }
}

// MARK: - Customize host sheet

struct CustomizeHostSheet: View {
    let host: Host

    @EnvironmentObject private var model: AppModel
    @Environment(\.moonTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var emoji: String
    @State private var symbol: String

    private let emojiChoices = ["🎮", "🕹️", "💻", "🖥️", "🎧", "🎲", "🚀", "📺", "🎯", "🧩", "⚡️", "🛠️"]
    private let symbolChoices = ["desktopcomputer", "laptopcomputer", "gamecontroller.fill", "display", "server.rack", "bolt.fill", "crown.fill", "house.fill", "airplane", "keyboard.fill", "star.fill", "wrench.and.screwdriver.fill"]

    init(host: Host) {
        self.host = host
        _name = State(initialValue: host.customName ?? "")
        _emoji = State(initialValue: host.customEmoji ?? "")
        _symbol = State(initialValue: host.customSymbol ?? "")
    }

    private var strings: Strings { model.strings }

    private var previewHost: Host {
        var h = host
        h.customName = name.nonEmptyTrimmed
        if !emoji.trimmed.isEmpty {
            h.customEmoji = emoji.trimmed
            h.customSymbol = nil
        } else if !symbol.trimmed.isEmpty {
            h.customSymbol = symbol.trimmed
            h.customEmoji = nil
        } else {
            h.customEmoji = nil
            h.customSymbol = nil
        }
        return h
    }

    var body: some View {
        ZStack {
            theme.windowBackground.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    Text(strings.f("customize.title", host.displayName))
                        .font(.system(size: 17, weight: .semibold, design: theme.typography.design))
                        .foregroundStyle(theme.label)
                    Spacer()
                    MoonIconButton(systemName: "xmark", hint: strings.t("add.close")) { close() }
                }

                // Live preview
                HStack(spacing: 11) {
                    RingedHostAvatar(host: previewHost, size: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(previewHost.displayName)
                            .font(.system(size: 15, weight: .semibold, design: theme.typography.design))
                            .foregroundStyle(theme.label)
                            .lineLimit(1)
                        Text(host.address)
                            .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                            .foregroundStyle(theme.secondaryLabel)
                    }
                    Spacer()
                }
                .padding(12)
                .surfaceCard(cornerRadius: 10)

                VStack(alignment: .leading, spacing: 5) {
                    fieldLabel(strings.t("customize.name"))
                    MoonField(placeholder: strings.t("customize.name.placeholder"), text: $name, systemImage: "textformat")
                }

                VStack(alignment: .leading, spacing: 5) {
                    fieldLabel(strings.t("customize.emoji"))
                    HStack(spacing: 8) {
                        MoonField(placeholder: strings.t("customize.emoji.placeholder"), text: Binding(get: { emoji }, set: { value in
                            emoji = value.count > 1 ? String(value.prefix(1)) : value
                            if !emoji.isEmpty { symbol = "" }
                        }), systemImage: "face.smiling")
                        .frame(width: 140)
                        MoonHScroll {
                            HStack(spacing: 4) {
                                ForEach(emojiChoices, id: \.self) { choice in
                                    Button {
                                        emoji = (emoji == choice) ? "" : choice
                                        if !emoji.isEmpty { symbol = "" }
                                    } label: {
                                        Text(choice)
                                            .font(.system(size: 16))
                                            .frame(width: 30, height: 30)
                                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(emoji == choice ? theme.accent.opacity(0.16) : theme.fill))
                                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(emoji == choice ? theme.accent : Color.clear, lineWidth: 1.5))
                                    }
                                    .buttonStyle(PressScaleButtonStyle())
                                }
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    fieldLabel(strings.t("customize.symbol"))
                    MoonField(placeholder: strings.t("customize.symbol.placeholder"), text: Binding(get: { symbol }, set: { symbol = $0; if !symbol.trimmed.isEmpty { emoji = "" } }), systemImage: "square.grid.2x2", mono: true)
                    MoonHScroll {
                        HStack(spacing: 5) {
                            ForEach(symbolChoices, id: \.self) { choice in
                                Button {
                                    symbol = (symbol == choice) ? "" : choice
                                    if !symbol.isEmpty { emoji = "" }
                                } label: {
                                    Image(systemName: choice)
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundStyle(symbol == choice ? theme.accent : theme.secondaryLabel)
                                        .frame(width: 32, height: 30)
                                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(symbol == choice ? theme.accent.opacity(0.16) : theme.fill))
                                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(symbol == choice ? theme.accent : Color.clear, lineWidth: 1.5))
                                }
                                .buttonStyle(PressScaleButtonStyle())
                                .help(choice)
                            }
                        }
                    }
                    Text(strings.t("customize.symbolHint"))
                        .font(.system(size: 11, weight: .regular, design: theme.typography.design))
                        .foregroundStyle(theme.secondaryLabel)
                }

                Spacer(minLength: 0)

                HStack(spacing: 8) {
                    MoonButton(title: strings.t("customize.reset"), kind: .ghost, compact: true) {
                        name = ""
                        emoji = ""
                        symbol = ""
                    }
                    Spacer()
                    MoonButton(title: strings.t("customize.cancel"), kind: .soft) { close() }
                    MoonButton(title: strings.t("customize.save"), systemImage: "checkmark", kind: .primary) {
                        model.customizeHost(id: host.id, name: name, emoji: emoji, symbol: symbol)
                        model.showToastKey("toast.saved", symbol: "checkmark.circle.fill")
                        close()
                    }
                }
            }
            .padding(20)
        }
        .frame(width: 540, height: 560)
        .onExitCommand { close() }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5, weight: .semibold, design: theme.typography.design))
            .foregroundStyle(theme.secondaryLabel)
    }

    private func close() {
        if model.activeSheet == .customize(host.id) { model.activeSheet = nil }
        dismiss()
    }
}
