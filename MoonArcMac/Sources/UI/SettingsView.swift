//
//  SettingsView.swift
//  MoonArc for macOS
//
//  Native Settings scene: sidebar categories and searchable grouped cards for
//  Appearance, Streaming, Controls, Network & Sync and About.
//

import SwiftUI
import AppKit

enum SettingsCategory: String, CaseIterable, Identifiable {
    case appearance, streaming, controls, network, about
    var id: String { rawValue }
    var titleKey: String { "settings.category.\(rawValue)" }
    var subtitleKey: String { "settings.\(rawValue).subtitle" }

    var symbol: String {
        switch self {
        case .appearance: return "paintbrush"
        case .streaming: return "play.rectangle"
        case .controls: return "gamecontroller"
        case .network: return "network"
        case .about: return "info.circle"
        }
    }
}

struct SettingsCardSpec: Identifiable {
    let id: String
    let category: SettingsCategory
    let titleKey: String
    let keywords: String
}

enum SettingsRegistry {
    static let specs: [SettingsCardSpec] = [
        .init(id: "appearanceMode", category: .appearance, titleKey: "settings.appearance", keywords: "appearance system light dark high contrast clair sombre contraste"),
        .init(id: "typography", category: .appearance, titleKey: "settings.typography", keywords: "typography rounded classic serif font police"),
        .init(id: "language", category: .appearance, titleKey: "settings.language", keywords: "language english french langue français"),
        .init(id: "preview", category: .appearance, titleKey: "settings.preview", keywords: "preview aperçu sample"),

        .init(id: "presets", category: .streaming, titleKey: "settings.presets", keywords: "presets profile preset balanced quality fast low 4k"),
        .init(id: "resolution", category: .streaming, titleKey: "settings.resolution", keywords: "resolution 720p 1080p 1440p 4k custom"),
        .init(id: "fps", category: .streaming, titleKey: "settings.fps", keywords: "fps frame rate images 60 90 120 144 240"),
        .init(id: "bitrate", category: .streaming, titleKey: "settings.bitrate", keywords: "bitrate débit mbps"),
        .init(id: "codec", category: .streaming, titleKey: "settings.codec", keywords: "codec h264 hevc video vidéo"),
        .init(id: "hdr", category: .streaming, titleKey: "settings.hdr", keywords: "hdr main10"),
        .init(id: "audio", category: .streaming, titleKey: "settings.audio", keywords: "audio stereo 5.1 7.1 surround stats clipboard presse-papiers"),
        .init(id: "advanced", category: .streaming, titleKey: "settings.advanced", keywords: "apollo virtual display refresh rate scale optimize"),

        .init(id: "keys", category: .controls, titleKey: "settings.card.keys", keywords: "keyboard clavier capture shortcuts raccourcis"),
        .init(id: "mouse", category: .controls, titleKey: "settings.card.mouse", keywords: "mouse souris pointer vitesse scroll défilement"),
        .init(id: "gamepad", category: .controls, titleKey: "settings.card.gamepad", keywords: "gamepad manette controllers manettes"),

        .init(id: "discovery", category: .network, titleKey: "settings.card.discovery", keywords: "bonjour discovery réseau network offline hors ligne refresh interval"),
        .init(id: "icloud", category: .network, titleKey: "settings.iCloudDrive", keywords: "icloud sync synchronisation drive"),

        .init(id: "aboutInfo", category: .about, titleKey: "settings.card.about", keywords: "about à propos version credits engine selftest auto-test"),
        .init(id: "reset", category: .about, titleKey: "settings.card.reset", keywords: "reset réinitialisation remove supprimer"),
    ]

    static func specs(for category: SettingsCategory) -> [SettingsCardSpec] {
        specs.filter { $0.category == category }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.moonIsSnapshot) private var snapshot

    @State private var searchText = ""
    @State private var resetSettingsConfirm = false
    @State private var resetHostsConfirm = false
    @State private var selftestResult: String?
    @State private var selftestPassed: Bool?

    private var theme: MoonTheme {
        MoonTheme(settings: model.settings, colorScheme: colorScheme, reduceMotion: reduceMotion)
    }

    private var strings: Strings { model.strings }
    private var query: String { searchText.trimmed.lowercased() }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    theme.windowBackground
                    MoonScroll {
                        VStack(alignment: .leading, spacing: 14) {
                            if query.isEmpty {
                                header
                                cards(for: model.settingsCategory)
                            } else {
                                searchResults
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.top, 18)
                        .padding(.bottom, 36)
                        .frame(maxWidth: 780, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .clipped()
            }
        }
        .environment(\.moonTheme, theme)
        .environment(\.moonStrings, model.strings)
        .tint(theme.accent)
        .frame(minWidth: 880, idealWidth: 920, minHeight: 620, idealHeight: 700)
        .preferredColorScheme(snapshot ? nil : model.settings.appearance.colorScheme)
        .confirmationDialog(strings.t("settings.reset.title"), isPresented: $resetSettingsConfirm, titleVisibility: .visible) {
            Button(strings.t("settings.reset.button"), role: .destructive) {
                withAnimation(.easeInOut(duration: 0.18)) { model.resetSettings() }
            }
            Button(strings.t("common.cancel"), role: .cancel) {}
        } message: {
            Text(strings.t("settings.reset.confirm"))
        }
        .confirmationDialog(strings.t("settings.resetHosts"), isPresented: $resetHostsConfirm, titleVisibility: .visible) {
            Button(strings.t("settings.resetHosts"), role: .destructive) { model.resetHosts() }
            Button(strings.t("common.cancel"), role: .cancel) {}
        } message: {
            Text(strings.t("settings.resetHosts.confirm"))
        }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        ZStack {
            if snapshot {
                (theme.isDark ? Color(hex: 0x232325) : Color(hex: 0xE6E6E8))
            } else {
                VisualEffectView(material: .sidebar, blending: .behindWindow).ignoresSafeArea()
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    BrandMark(size: 24)
                    Text(strings.t("settings.title"))
                        .font(.system(size: 15, weight: .semibold, design: theme.typography.design))
                        .foregroundStyle(theme.label)
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(theme.secondaryLabel)
                    if snapshot {
                        Text(strings.t("settings.search"))
                            .font(.system(size: 12.5, weight: .regular, design: theme.typography.design))
                            .foregroundStyle(theme.secondaryLabel)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        TextField(strings.t("settings.search"), text: $searchText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5, weight: .regular, design: theme.typography.design))
                            .foregroundStyle(theme.label)
                        if !searchText.isEmpty {
                            Button {
                                searchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(theme.tertiaryLabel)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.fill))
                .padding(.horizontal, 10)

                VStack(spacing: 2) {
                    ForEach(SettingsCategory.allCases) { category in
                        SettingsCategoryRow(category: category,
                                            selected: query.isEmpty && model.settingsCategory == category,
                                            matchCount: query.isEmpty ? nil : matchCount(for: category)) {
                            if reduceMotion {
                                model.settingsCategory = category
                                searchText = ""
                            } else {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.9)) {
                                    model.settingsCategory = category
                                    searchText = ""
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)

                Spacer()

                Text("MoonArc 1.0")
                    .font(.system(size: 10.5, weight: .regular, design: theme.typography.design))
                    .foregroundStyle(theme.secondaryLabel)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }
        }
        .frame(width: 208)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(strings.t(model.settingsCategory.titleKey))
                .font(.system(size: 26, weight: .bold, design: theme.typography.design))
                .foregroundStyle(theme.label)
            Text(strings.t(model.settingsCategory.subtitleKey))
                .font(.system(size: 13, weight: .regular, design: theme.typography.design))
                .foregroundStyle(theme.secondaryLabel)
        }
        .padding(.bottom, 4)
    }

    private func matchCount(for category: SettingsCategory) -> Int {
        SettingsRegistry.specs(for: category).filter { matches($0) }.count
    }

    private func matches(_ spec: SettingsCardSpec) -> Bool {
        guard !query.isEmpty else { return false }
        let title = strings.t(spec.titleKey).lowercased()
        return title.contains(query) || spec.keywords.contains(query)
    }

    @ViewBuilder
    private var searchResults: some View {
        let results = SettingsRegistry.specs.filter { matches($0) }
        VStack(alignment: .leading, spacing: 12) {
            Text(strings.f("hosts.search.results", searchText.trimmed))
                .font(.system(size: 12, weight: .medium, design: theme.typography.design))
                .foregroundStyle(theme.secondaryLabel)
            if results.isEmpty {
                EmptyStateView(systemImage: "magnifyingglass",
                               title: strings.t("hosts.empty.search.title"),
                               message: strings.f("settings.search.empty", searchText.trimmed)) {
                    EmptyView()
                }
                .frame(maxWidth: .infinity)
            } else {
                ForEach(SettingsCategory.allCases) { category in
                    let items = results.filter { $0.category == category }
                    if !items.isEmpty {
                        Text(strings.t(category.titleKey))
                            .font(.system(size: 12, weight: .semibold, design: theme.typography.design))
                            .foregroundStyle(theme.secondaryLabel)
                            .padding(.top, 4)
                        ForEach(items) { spec in
                            cardView(spec.id)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func cards(for category: SettingsCategory) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(SettingsRegistry.specs(for: category)) { spec in
                cardView(spec.id)
            }
        }
    }

    // MARK: Bindings

    private func streamBinding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(get: { model.settings[keyPath: keyPath] }, set: { value in
            model.settings[keyPath: keyPath] = value
            model.settings.preferredPresetID = nil
        })
    }

    private var resolutionBinding: Binding<ResolutionPreset> {
        Binding(get: { model.settings.resolutionPreset }, set: { value in
            model.settings.resolutionPreset = value
            if let size = value.size {
                model.settings.customWidth = Int(size.width)
                model.settings.customHeight = Int(size.height)
            }
            model.settings.preferredPresetID = nil
        })
    }

    private var bitrateBinding: Binding<Double> {
        Binding(get: { Double(model.settings.bitrateKbps) }, set: { value in
            model.settings.bitrateKbps = Int(value)
            model.settings.preferredPresetID = nil
        })
    }

    private var widthText: Binding<String> {
        Binding(get: { String(model.settings.customWidth) }, set: { text in
            if let value = Int(text.filter { $0.isNumber }), value > 0 {
                model.settings.customWidth = value
                model.settings.resolutionPreset = .custom
                model.settings.preferredPresetID = nil
            }
        })
    }

    private var heightText: Binding<String> {
        Binding(get: { String(model.settings.customHeight) }, set: { text in
            if let value = Int(text.filter { $0.isNumber }), value > 0 {
                model.settings.customHeight = value
                model.settings.resolutionPreset = .custom
                model.settings.preferredPresetID = nil
            }
        })
    }

    private var refreshText: Binding<String> {
        Binding(get: { String(model.settings.refreshRateMilliHz) }, set: { text in
            if let value = Int(text.filter { $0.isNumber }), value > 0 {
                model.settings.refreshRateMilliHz = min(max(value, 30000), 500000)
                model.settings.preferredPresetID = nil
            }
        })
    }

    // MARK: Cards

    @ViewBuilder
    private func cardView(_ id: String) -> some View {
        switch id {
        case "appearanceMode": appearanceCard
        case "typography": typographyCard
        case "language": languageCard
        case "preview": previewCard
        case "presets": presetsCard
        case "resolution": resolutionCard
        case "fps": fpsCard
        case "bitrate": bitrateCard
        case "codec": codecCard
        case "hdr": hdrCard
        case "audio": audioCard
        case "advanced": advancedCard
        case "keys": keysCard
        case "mouse": mouseCard
        case "gamepad": gamepadCard
        case "discovery": discoveryCard
        case "icloud": icloudCard
        case "aboutInfo": aboutCard
        case "reset": resetCard
        default: EmptyView()
        }
    }

    private var appearanceCard: some View {
        SettingsCard(title: strings.t("settings.appearance"), systemImage: "circle.lefthalf.filled") {
            MoonSegmentedPicker(
                options: [
                    .init(id: AppearanceMode.system, title: strings.t("appearance.system"), systemImage: "circle.lefthalf.filled"),
                    .init(id: AppearanceMode.light, title: strings.t("appearance.light"), systemImage: "sun.max"),
                    .init(id: AppearanceMode.dark, title: strings.t("appearance.dark"), systemImage: "moon")
                ],
                selection: Binding(get: { model.settings.appearance }, set: { value in
                    if reduceMotion { model.settings.appearance = value } else {
                        withAnimation(.easeInOut(duration: 0.2)) { model.settings.appearance = value }
                    }
                }))
            SettingToggle(title: strings.t("settings.highContrast"), subtitle: strings.t("settings.highContrast.help"),
                          isOn: Binding(get: { model.settings.highContrast }, set: { model.settings.highContrast = $0 }))
        }
    }

    private var typographyCard: some View {
        SettingsCard(title: strings.t("settings.typography"), systemImage: "textformat") {
            MoonSegmentedPicker(
                options: [
                    .init(id: TypographyKind.rounded, title: strings.t("settings.typography.rounded")),
                    .init(id: TypographyKind.classic, title: strings.t("settings.typography.classic")),
                    .init(id: TypographyKind.serif, title: strings.t("settings.typography.serif"))
                ],
                selection: Binding(get: { model.settings.typography }, set: { model.settings.typography = $0 }))
            HStack(spacing: 10) {
                Text("MoonArc")
                    .font(.system(size: 18, weight: .semibold, design: model.settings.typography.design))
                    .foregroundStyle(theme.label)
                Text("Your PCs")
                    .font(.system(size: 14, weight: .regular, design: model.settings.typography.design))
                    .foregroundStyle(theme.secondaryLabel)
                Spacer()
                Text("0123456789")
                    .font(.system(size: 12, weight: .medium, design: model.settings.typography.design))
                    .foregroundStyle(theme.secondaryLabel)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.fill))
        }
    }

    private var languageCard: some View {
        SettingsCard(title: strings.t("settings.language"), systemImage: "globe") {
            MoonSegmentedPicker(
                options: [.init(id: AppLanguage.en, title: "English"), .init(id: AppLanguage.fr, title: "Français")],
                selection: Binding(get: { model.settings.language }, set: { model.settings.language = $0 }))
                .accessibilityLabel(Text(strings.t("settings.language")))
            Text(strings.t("settings.language.help"))
                .font(.system(size: 11.5, weight: .regular, design: theme.typography.design))
                .foregroundStyle(theme.secondaryLabel)
        }
    }

    private var previewCard: some View {
        SettingsCard(title: strings.t("settings.preview"), systemImage: "eye") {
            let sample = DemoData.studioPC()
            HStack(spacing: 10) {
                RingedHostAvatar(host: sample, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(strings.t("settings.preview.host"))
                        .font(.system(size: 13.5, weight: .semibold, design: theme.typography.design))
                        .foregroundStyle(theme.label)
                    Text(verbatim: strings.t("hosts.online") + " · 4 ms")
                        .font(.system(size: 11.5, weight: .regular, design: theme.typography.design))
                        .foregroundStyle(theme.secondaryLabel)
                }
                Spacer()
                Pill(text: strings.t("settings.preview.running"), systemImage: "play.fill", tint: theme.accentFill, filled: true)
                if let app = sample.apps.first {
                    AppArtworkView(app: app, index: 0, cornerRadius: 6)
                        .frame(width: 32, height: 48)
                }
            }
            .padding(11)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.fill.opacity(0.6)))
        }
    }

    private var presetsCard: some View {
        SettingsCard(title: strings.t("settings.presets"), systemImage: "slider.horizontal.3") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(StreamPreset.all) { preset in
                    let selected = model.settings.preferredPresetID == preset.id
                    let title = strings.t(model.settings.language == .fr ? preset.titleFR : preset.titleEN)
                    Button {
                        if reduceMotion { model.settings.apply(preset) } else {
                            withAnimation(.easeInOut(duration: 0.16)) { model.settings.apply(preset) }
                        }
                        model.showToast(strings.f("settings.preset.applied", title), symbol: "checkmark.circle.fill")
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 5) {
                                Text(title)
                                    .font(.system(size: 12.5, weight: .semibold, design: theme.typography.design))
                                    .foregroundStyle(theme.label)
                                Spacer(minLength: 0)
                                if selected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(theme.accent)
                                }
                            }
                            Text(strings.t(model.settings.language == .fr ? preset.subtitleFR : preset.subtitleEN))
                                .font(.system(size: 10.5, weight: .regular, design: theme.typography.design))
                                .foregroundStyle(theme.secondaryLabel)
                                .multilineTextAlignment(.leading)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(9)
                        .frame(maxWidth: .infinity, minHeight: 54, alignment: .topLeading)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(selected ? theme.accent.opacity(0.12) : theme.fill))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(selected ? theme.accent : Color.clear, lineWidth: 1.5))
                    }
                    .buttonStyle(PressScaleButtonStyle(scale: 0.98))
                }
            }
        }
    }

    private var resolutionCard: some View {
        SettingsCard(title: strings.t("settings.resolution"), systemImage: "rectangle.dashed") {
            MoonSegmentedPicker(
                options: [
                    .init(id: ResolutionPreset.p720, title: "720p"),
                    .init(id: ResolutionPreset.p1080, title: "1080p"),
                    .init(id: ResolutionPreset.p1440, title: "1440p"),
                    .init(id: ResolutionPreset.p4k, title: "4K"),
                    .init(id: ResolutionPreset.custom, title: strings.t("settings.custom"))
                ],
                selection: resolutionBinding)
            if model.settings.resolutionPreset == .custom {
                HStack(spacing: 8) {
                    MoonField(placeholder: strings.t("settings.width"), text: widthText, mono: true)
                    MoonField(placeholder: strings.t("settings.height"), text: heightText, mono: true)
                }
            }
            Text(verbatim: "\(Int(model.settings.resolution.width)) × \(Int(model.settings.resolution.height))")
                .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                .foregroundStyle(theme.secondaryLabel)
        }
    }

    private var fpsCard: some View {
        SettingsCard(title: strings.t("settings.fps"), systemImage: "speedometer") {
            FlowLayout(spacing: 6) {
                ForEach([30, 60, 90, 120, 144, 240], id: \.self) { value in
                    let selected = model.settings.fps == value && !(value == 60 && model.settings.fractionalRefresh)
                    Button {
                        model.settings.fps = value
                        if value != 60 { model.settings.fractionalRefresh = false }
                        model.settings.preferredPresetID = nil
                    } label: {
                        Text(strings.f("settings.fps.value", value))
                            .font(.system(size: 12, weight: .medium, design: theme.typography.design))
                            .foregroundStyle(selected ? theme.onAccent : theme.label)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(selected ? theme.accentFill : theme.fill))
                    }
                    .buttonStyle(PressScaleButtonStyle(scale: 0.97))
                }
            }
            SettingToggle(title: strings.t("settings.fractional"),
                          isOn: Binding(get: { model.settings.fractionalRefresh }, set: { value in
                              model.settings.fractionalRefresh = value
                              if value { model.settings.fps = 60 }
                          }),
                          disabled: model.settings.fps != 60 || model.settings.customRefreshRate)
        }
    }

    private var bitrateCard: some View {
        SettingsCard(title: strings.t("settings.bitrate"), systemImage: "waveform") {
            HStack(spacing: 10) {
                Slider(value: bitrateBinding, in: 2000...100000, step: 1000)
                    .tint(theme.accentFill)
                    .accessibilityLabel(Text(strings.t("settings.bitrate")))
                Text(verbatim: DecimalFormat.mbps(Double(model.settings.bitrateKbps) / 1000.0) + " Mbit/s")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(theme.secondaryLabel)
                    .frame(width: 96, alignment: .trailing)
            }
            Text(verbatim: "\(model.settings.bitrateKbps) kbit/s")
                .font(.system(size: 11, weight: .regular, design: .monospaced))
                .foregroundStyle(theme.secondaryLabel)
        }
    }

    private var codecCard: some View {
        SettingsCard(title: strings.t("settings.codec"), systemImage: "film") {
            MoonSegmentedPicker(
                options: [
                    .init(id: VideoCodecPref.auto, title: strings.t("codec.auto")),
                    .init(id: VideoCodecPref.h264, title: "H.264"),
                    .init(id: VideoCodecPref.hevc, title: "HEVC")
                ],
                selection: streamBinding(\.codec))
        }
    }

    private var hdrCard: some View {
        SettingsCard(title: strings.t("settings.hdr"), systemImage: "sun.max") {
            SettingToggle(title: strings.t("settings.hdr.toggle"), subtitle: strings.t("settings.hdr.help"),
                          isOn: streamBinding(\.hdr),
                          disabled: model.settings.codec == .h264)
        }
    }

    private var audioCard: some View {
        SettingsCard(title: strings.t("settings.audio"), systemImage: "speaker.wave.2") {
            MoonSegmentedPicker(
                options: [
                    .init(id: AudioMode.stereo, title: "Stereo"),
                    .init(id: AudioMode.surround51, title: "5.1"),
                    .init(id: AudioMode.surround71, title: "7.1")
                ],
                selection: Binding(get: { model.settings.audioMode }, set: { model.settings.audioMode = $0 }))
            SettingToggle(title: strings.t("settings.stats"), isOn: Binding(get: { model.settings.statisticsOverlay }, set: { model.settings.statisticsOverlay = $0 }))
            SettingToggle(title: strings.t("settings.clipboardSync"), subtitle: strings.t("settings.clipboardSync.help"),
                          isOn: Binding(get: { model.settings.clipboardSync }, set: { model.settings.clipboardSync = $0 }))
        }
    }

    private var advancedCard: some View {
        SettingsCard(title: strings.t("settings.advanced"), systemImage: "wand.and.rays") {
            SettingToggle(title: strings.t("settings.customRefresh"), subtitle: strings.t("settings.customRefresh.help"),
                          isOn: streamBinding(\.customRefreshRate))
            if model.settings.customRefreshRate {
                HStack(spacing: 8) {
                    Text(strings.t("settings.refresh.milliHz"))
                        .font(.system(size: 12, weight: .regular, design: theme.typography.design))
                        .foregroundStyle(theme.secondaryLabel)
                    MoonField(placeholder: "60000", text: refreshText, mono: true)
                        .frame(width: 130)
                    Text(verbatim: "≈ " + DecimalFormat.refresh(model.settings.refreshRateMilliHz))
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(theme.secondaryLabel)
                    Spacer()
                }
            }
            SettingToggle(title: strings.t("settings.virtualDisplay"), subtitle: strings.t("settings.virtualDisplay.help"),
                          isOn: streamBinding(\.virtualDisplay))
            HStack(spacing: 10) {
                Text(strings.t("settings.scaleFactor"))
                    .font(.system(size: 12, weight: .medium, design: theme.typography.design))
                    .foregroundStyle(theme.label)
                Slider(value: Binding(get: { Double(model.settings.scaleFactor) }, set: { value in
                    model.settings.scaleFactor = Int(value)
                    model.settings.preferredPresetID = nil
                }), in: 50...200, step: 5)
                .tint(theme.accentFill)
                Text(strings.f("settings.scale.value", model.settings.scaleFactor))
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(theme.secondaryLabel)
                    .frame(width: 44, alignment: .trailing)
            }
            Text(strings.t("settings.scaleFactor.help"))
                .font(.system(size: 11, weight: .regular, design: theme.typography.design))
                .foregroundStyle(theme.secondaryLabel)
            SettingToggle(title: strings.t("settings.optimize"), isOn: streamBinding(\.optimizeGameSettings))
            SettingToggle(title: strings.t("settings.playAudioOnPC"), isOn: Binding(get: { model.settings.playAudioOnPC }, set: { model.settings.playAudioOnPC = $0 }))
        }
    }

    private var keysCard: some View {
        SettingsCard(title: strings.t("settings.card.keys"), systemImage: "keyboard") {
            SettingToggle(title: strings.t("settings.captureKeyboard"), subtitle: strings.t("settings.captureKeyboard.help"),
                          isOn: Binding(get: { model.settings.captureKeyboard }, set: { model.settings.captureKeyboard = $0 }))
            Text(strings.t("settings.shortcuts"))
                .font(.system(size: 11, weight: .regular, design: theme.typography.design))
                .foregroundStyle(theme.secondaryLabel)
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.fill.opacity(0.6)))
        }
    }

    private var mouseCard: some View {
        SettingsCard(title: strings.t("settings.card.mouse"), systemImage: "computermouse") {
            SettingToggle(title: strings.t("settings.captureMouse"), subtitle: strings.t("settings.captureMouse.help"),
                          isOn: Binding(get: { model.settings.captureMouse }, set: { model.settings.captureMouse = $0 }))
            HStack(spacing: 10) {
                Text(strings.t("settings.mouseSensitivity"))
                    .font(.system(size: 12, weight: .medium, design: theme.typography.design))
                    .foregroundStyle(theme.label)
                Slider(value: Binding(get: { model.settings.mouseSensitivity }, set: { model.settings.mouseSensitivity = ($0 * 10).rounded() / 10 }), in: 0.4...2.5, step: 0.1)
                    .tint(theme.accentFill)
                Text(strings.f("settings.speed.value", model.settings.mouseSensitivity))
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(theme.secondaryLabel)
                    .frame(width: 44, alignment: .trailing)
            }
            SettingToggle(title: strings.t("settings.invertScroll"), isOn: Binding(get: { model.settings.invertScroll }, set: { model.settings.invertScroll = $0 }))
        }
    }

    private var gamepadCard: some View {
        SettingsCard(title: strings.t("settings.card.gamepad"), systemImage: "gamecontroller") {
            SettingToggle(title: strings.t("settings.gamepad"), subtitle: strings.t("settings.gamepad.help"),
                          isOn: Binding(get: { model.settings.gamepadEnabled }, set: { model.settings.gamepadEnabled = $0 }))
            SettingToggle(title: strings.t("settings.swapAB"), isOn: Binding(get: { model.settings.swapABButtons }, set: { model.settings.swapABButtons = $0 }))
        }
    }

    private var discoveryCard: some View {
        SettingsCard(title: strings.t("settings.card.discovery"), systemImage: "wifi") {
            SettingToggle(title: strings.t("settings.autoDiscover"), subtitle: strings.t("settings.autoDiscover.help"),
                          isOn: Binding(get: { model.settings.autoDiscover }, set: { value in
                              model.settings.autoDiscover = value
                              if value { model.startDiscovery() }
                          }))
            SettingToggle(title: strings.t("settings.showOffline"), isOn: Binding(get: { model.settings.showOfflineHosts }, set: { model.settings.showOfflineHosts = $0 }))
            HStack(spacing: 10) {
                Text(strings.t("settings.refreshInterval"))
                    .font(.system(size: 12, weight: .medium, design: theme.typography.design))
                    .foregroundStyle(theme.label)
                Slider(value: Binding(get: { Double(model.settings.refreshInterval) }, set: { model.settings.refreshInterval = Int($0) }), in: 10...180, step: 5)
                    .tint(theme.accentFill)
                Text(strings.f("settings.refresh.unit", model.settings.refreshInterval))
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(theme.secondaryLabel)
                    .frame(width: 44, alignment: .trailing)
            }
        }
    }

    private var icloudCard: some View {
        SettingsCard(title: strings.t("settings.iCloudDrive"), systemImage: "icloud") {
            SettingToggle(title: strings.t("settings.iCloudSync"), subtitle: strings.t("settings.iCloudSync.help"),
                          isOn: Binding(get: { model.settings.iCloudSync }, set: { model.settings.iCloudSync = $0 }))
            HStack(spacing: 5) {
                Image(systemName: AppPaths.iCloudDriveMoonArcDirectory != nil ? "checkmark.circle.fill" : "minus.circle")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(AppPaths.iCloudDriveMoonArcDirectory != nil ? theme.success : theme.tertiaryLabel)
                Text(strings.t(AppPaths.iCloudDriveMoonArcDirectory != nil ? "settings.icloud.available" : "settings.icloud.unavailable"))
                    .font(.system(size: 11.5, weight: .regular, design: theme.typography.design))
                    .foregroundStyle(theme.secondaryLabel)
            }
        }
    }

    private var aboutCard: some View {
        SettingsCard(title: strings.t("settings.card.about"), systemImage: "info.circle") {
            HStack(alignment: .center, spacing: 11) {
                BrandMark(size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("MoonArc")
                        .font(.system(size: 17, weight: .semibold, design: theme.typography.design))
                        .foregroundStyle(theme.label)
                    Text(strings.t("settings.about.version") + " 1.0 (1)")
                        .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                        .foregroundStyle(theme.secondaryLabel)
                }
                Spacer()
            }
            VStack(alignment: .leading, spacing: 5) {
                aboutRow(systemImage: "cpu", title: strings.t("settings.about.engine"), value: strings.t("settings.about.engine.value"))
                aboutRow(systemImage: "folder", title: strings.t("settings.about.paths"), value: AppPaths.baseDirectory.path, mono: true)
            }
            Text(strings.t("settings.about.credits"))
                .font(.system(size: 11, weight: .regular, design: theme.typography.design))
                .foregroundStyle(theme.secondaryLabel)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                MoonButton(title: strings.t("settings.about.reveal"), systemImage: "folder", kind: .soft, compact: true) {
                    NSWorkspace.shared.activateFileViewerSelecting([AppPaths.baseDirectory])
                }
                MoonButton(title: strings.t("settings.about.selftest"), systemImage: "checkmark.shield", kind: .soft, compact: true) {
                    let report = SelfTest.runAll()
                    selftestPassed = report.passed
                    selftestResult = report.passed ? strings.t("settings.about.selftest.pass") : strings.f("settings.about.selftest.fail", report.failedCount)
                    model.settings.lastSelftestPassed = report.passed
                    model.showToast(selftestResult ?? "", symbol: report.passed ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                }
                Spacer()
            }
            if let result = selftestResult {
                HStack(spacing: 5) {
                    Image(systemName: selftestPassed == true ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(selftestPassed == true ? theme.success : theme.danger)
                    Text(result)
                        .font(.system(size: 12, weight: .medium, design: theme.typography.design))
                        .foregroundStyle(theme.label)
                }
            }
        }
    }

    private func aboutRow(systemImage: String, title: String, value: String, mono: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(theme.secondaryLabel)
                .frame(width: 16)
            Text(title)
                .font(.system(size: 11.5, weight: .regular, design: theme.typography.design))
                .foregroundStyle(theme.secondaryLabel)
                .frame(width: 118, alignment: .leading)
            Text(value)
                .font(mono ? .system(size: 10.5, weight: .regular, design: .monospaced) : .system(size: 11.5, weight: .medium, design: theme.typography.design))
                .foregroundStyle(theme.label)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
        }
    }

    private var resetCard: some View {
        SettingsCard(title: strings.t("settings.card.reset"), systemImage: "arrow.counterclockwise") {
            HStack(spacing: 8) {
                MoonButton(title: strings.t("settings.reset.button"), systemImage: "arrow.counterclockwise", kind: .soft, compact: true) {
                    resetSettingsConfirm = true
                }
                MoonButton(title: strings.t("settings.resetHosts"), systemImage: "trash", kind: .danger, compact: true) {
                    resetHostsConfirm = true
                }
                Spacer()
            }
            Text(strings.t("settings.reset.confirm"))
                .font(.system(size: 11, weight: .regular, design: theme.typography.design))
                .foregroundStyle(theme.secondaryLabel)
        }
    }
}

// MARK: - Pieces

struct SettingsCard<Content: View>: View {
    let title: String
    var systemImage: String? = nil
    @ViewBuilder var content: () -> Content

    @Environment(\.moonTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                if let symbol = systemImage {
                    Image(systemName: symbol)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(theme.secondaryLabel)
                        .frame(width: 16)
                }
                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: theme.typography.design))
                    .foregroundStyle(theme.label)
                Spacer()
            }
            content()
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard(cornerRadius: 12)
    }
}

struct SettingToggle: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool
    var disabled: Bool = false

    @Environment(\.moonTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium, design: theme.typography.design))
                    .foregroundStyle(disabled ? theme.tertiaryLabel : theme.label)
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.system(size: 11.5, weight: .regular, design: theme.typography.design))
                        .foregroundStyle(theme.secondaryLabel)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            MoonSwitch(isOn: $isOn)
                .disabled(disabled)
                .opacity(disabled ? 0.5 : 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(title))
    }
}

struct SettingsCategoryRow: View {
    let category: SettingsCategory
    let selected: Bool
    var matchCount: Int? = nil
    let action: () -> Void

    @Environment(\.moonTheme) private var theme
    @Environment(\.moonStrings) private var strings
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: category.symbol)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(selected ? theme.onAccent : theme.secondaryLabel)
                    .frame(width: 18)
                Text(strings.t(category.titleKey))
                    .font(.system(size: 13, weight: selected ? .semibold : .medium, design: theme.typography.design))
                    .foregroundStyle(selected ? Color.white : theme.label)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let count = matchCount {
                    Text(verbatim: "\(count)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(selected ? Color.white.opacity(0.85) : theme.secondaryLabel)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(selected ? theme.accentFill : (hovering ? theme.fill : Color.clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// MARK: - Formatting helpers

enum DecimalFormat {
    static func mbps(_ value: Double) -> String {
        String(format: "%.1f", value)
    }

    static func refresh(_ milliHz: Int) -> String {
        if milliHz % 1000 == 0 { return "\(milliHz / 1000) Hz" }
        return String(format: "%.2f Hz", Double(milliHz) / 1000.0)
    }
}
