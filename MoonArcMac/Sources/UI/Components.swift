//
//  Components.swift
//  MoonArc for macOS
//
//  Standard macOS-style controls: bordered buttons, icon buttons, badges,
//  segmented pickers, switches and app artwork tiles.
//

import SwiftUI

// MARK: - Button styles

struct PressScaleButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.97
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.86), value: configuration.isPressed)
    }
}

struct MoonButton: View {
    enum Kind { case primary, soft, ghost, danger }
    let title: String
    var systemImage: String? = nil
    var kind: Kind = .soft
    var compact: Bool = false
    var fillWidth: Bool = false
    var action: () -> Void

    @Environment(\.moonTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false

    private var foreground: Color {
        switch kind {
        case .primary: return theme.onAccent
        case .soft, .ghost: return theme.label
        case .danger: return theme.danger
        }
    }

    private var borderColor: Color {
        switch kind {
        case .primary: return Color.clear
        case .soft: return theme.cardBorder
        case .ghost: return Color.clear
        case .danger: return theme.danger.opacity(hovering ? 0.55 : 0.30)
        }
    }

    @ViewBuilder private var backgroundFill: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        switch kind {
        case .primary:
            shape.fill(theme.accentFill)
                .overlay(shape.fill(Color.white.opacity(hovering ? 0.10 : 0)))
        case .soft:
            shape.fill(hovering ? theme.fillStrong : theme.fill)
        case .ghost:
            shape.fill(hovering ? theme.fill : Color.clear)
        case .danger:
            shape.fill(hovering ? theme.danger.opacity(0.12) : theme.fill)
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol = systemImage {
                    Image(systemName: symbol)
                        .font(.system(size: compact ? 11 : 12, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: compact ? 12 : 13, weight: .semibold, design: theme.typography.design))
                    .lineLimit(1)
            }
            .padding(.horizontal, compact ? 10 : 13)
            .padding(.vertical, compact ? 5 : 7)
            .frame(maxWidth: fillWidth ? .infinity : nil)
            .foregroundStyle(foreground)
            .background(backgroundFill)
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(borderColor, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .opacity(enabled ? 1 : 0.45)
        }
        .buttonStyle(PressScaleButtonStyle())
        .onHover { value in hovering = value }
        .accessibilityLabel(Text(title))
    }
}

struct MoonIconButton: View {
    let systemName: String
    var hint: String = ""
    var size: CGFloat = 28
    var tint: Color? = nil
    var spinning: Bool = false
    var action: () -> Void

    @Environment(\.moonTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.46, weight: .medium))
                .foregroundStyle(tint ?? (hovering ? theme.label : theme.secondaryLabel))
                .rotationEffect(.degrees(spinning && !reduceMotion ? 360 : 0))
                .animation(spinning && !reduceMotion ? .linear(duration: 1.0).repeatForever(autoreverses: false) : .default, value: spinning)
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(hovering ? theme.fill : Color.clear))
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle(scale: 0.94))
        .onHover { hovering = $0 }
        .help(hint)
        .accessibilityLabel(Text(hint.isEmpty ? systemName : hint))
    }
}

// MARK: - Brand mark

struct BrandMark: View {
    var size: CGFloat = 28
    @Environment(\.moonTheme) private var theme

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x2F9BFF), Color(hex: 0x0071E3)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            Image(systemName: "moon.fill")
                .font(.system(size: size * 0.46, weight: .semibold))
                .foregroundStyle(Color.white)
                .rotationEffect(.degrees(-16))
                .offset(x: -size * 0.02)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Badges

struct Pill: View {
    let text: String
    var systemImage: String? = nil
    var tint: Color? = nil
    var filled: Bool = false

    @Environment(\.moonTheme) private var theme

    var body: some View {
        HStack(spacing: 4) {
            if let symbol = systemImage {
                Image(systemName: symbol)
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(filled ? theme.onAccent : (tint ?? theme.secondaryLabel))
            }
            Text(text)
                .font(.system(size: 11, weight: .medium, design: theme.typography.design))
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .foregroundStyle(filled ? theme.onAccent : theme.label)
        .background(Capsule().fill(filled ? (tint ?? theme.accentFill) : theme.fill))
        .accessibilityElement(children: .combine)
    }
}

struct StatusDot: View {
    var color: Color
    var pulsing: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        ZStack {
            if pulsing && !reduceMotion {
                Circle().fill(color.opacity(0.35)).frame(width: 12, height: 12)
                    .scaleEffect(pulse ? 1.3 : 0.7).opacity(pulse ? 0.0 : 0.8)
                    .animation(.easeOut(duration: 1.4).repeatForever(autoreverses: false), value: pulse)
            }
            Circle().fill(color).frame(width: 7, height: 7)
        }
        .frame(width: 9, height: 9)
        .onAppear { pulse = true }
    }
}

// MARK: - Host avatar

struct HostAvatarView: View {
    let host: Host
    var size: CGFloat = 40

    @Environment(\.moonTheme) private var theme

    private var emoji: String? { host.customEmoji?.nonEmptyTrimmed }
    private var symbol: String { host.customSymbol?.nonEmptyTrimmed ?? "desktopcomputer" }

    var body: some View {
        let radius = size * 0.24
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(theme.fill)
            if let emoji = emoji, !emoji.isEmpty {
                Text(emoji)
                    .font(.system(size: size * 0.48))
            } else {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.42, weight: .medium))
                    .foregroundStyle(theme.accent)
            }
        }
        .frame(width: size, height: size)
        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(theme.cardBorder, lineWidth: 1))
        .accessibilityHidden(true)
    }
}

// MARK: - Favorite star

struct FavoriteButton: View {
    let isOn: Bool
    var size: CGFloat = 15
    let action: () -> Void

    @Environment(\.moonTheme) private var theme
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: isOn ? "star.fill" : "star")
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(isOn ? theme.warning : (hovering ? theme.label : theme.secondaryLabel))
                .frame(width: size * 1.9, height: size * 1.9)
                .background(Circle().fill(hovering ? theme.fill : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle(scale: 0.9))
        .onHover { hovering = $0 }
    }
}

// MARK: - Segmented picker

struct MoonSegmentedPicker<Value: Hashable>: View {
    struct Option: Identifiable {
        let id: Value
        let title: String
        var systemImage: String? = nil
    }

    let options: [Option]
    let selection: Binding<Value>
    var onSelect: ((Value) -> Void)? = nil

    @Namespace private var namespace
    @Environment(\.moonTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let selected = option.id == selection.wrappedValue
                Button {
                    if reduceMotion {
                        selection.wrappedValue = option.id
                    } else {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.9)) {
                            selection.wrappedValue = option.id
                        }
                    }
                    onSelect?(option.id)
                } label: {
                    HStack(spacing: 5) {
                        if let symbol = option.systemImage {
                            Image(systemName: symbol).font(.system(size: 11, weight: .medium))
                        }
                        Text(option.title)
                            .font(.system(size: 12, weight: selected ? .semibold : .medium, design: theme.typography.design))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .foregroundStyle(selected ? theme.label : theme.secondaryLabel)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(theme.selectedSegment)
                                .shadow(color: Color.black.opacity(theme.isDark ? 0.0 : 0.12), radius: 1.5, x: 0, y: 0.5)
                                .matchedGeometryEffect(id: "segment", in: namespace)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.fill))
    }
}

// MARK: - Switch

struct MoonSwitch: View {
    @Binding var isOn: Bool
    @Environment(\.moonTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            if reduceMotion { isOn.toggle() } else {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) { isOn.toggle() }
            }
        } label: {
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(isOn ? theme.accentFill : theme.fillStrong)
                    .frame(width: 38, height: 22)
                Circle()
                    .fill(Color.white)
                    .frame(width: 18, height: 18)
                    .shadow(color: Color.black.opacity(0.20), radius: 1.5, x: 0, y: 1)
                    .offset(x: isOn ? 17 : 2)
            }
            .frame(width: 38, height: 22)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
        .accessibilityValue(Text(isOn ? "On" : "Off"))
    }
}

// MARK: - Toast

struct ToastView: View {
    let toast: Toast
    @Environment(\.moonTheme) private var theme

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: toast.symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(theme.accent)
            Text(toast.text)
                .font(.system(size: 12.5, weight: .medium, design: theme.typography.design))
                .foregroundStyle(theme.label)
                .lineLimit(2)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .surfaceCard(cornerRadius: 10)
        .shadow(color: Color.black.opacity(theme.isDark ? 0.35 : 0.14), radius: 12, x: 0, y: 6)
    }
}

// MARK: - App artwork

enum AppArtwork {
    private static let symbolMap: [(keys: [String], symbol: String)] = [
        (["remote input", "remote desktop"], "keyboard.fill"),
        (["terminate"], "power"),
        (["cyberpunk"], "bolt.fill"),
        (["baldur", "gate"], "shield.lefthalf.filled"),
        (["hollow"], "moon.fill"),
        (["stardew", "valley", "farm"], "leaf.fill"),
        (["hades"], "flame.fill"),
        (["steam"], "gamecontroller.fill"),
        (["celeste"], "mountain.2.fill"),
        (["it takes two"], "person.2.fill"),
        (["desktop"], "menubar.dock.rectangle"),
        (["playnite"], "square.stack.3d.up.fill"),
        (["retroarch", "retro"], "arcade.stick.console.fill"),
        (["terraria"], "tree.fill"),
        (["moonlight", "moonrise"], "moon"),
        (["emulator"], "arcade.stick"),
        (["minecraft", "craft"], "cube.fill"),
        (["racing", "forza"], "car.fill"),
        (["elden", "ring"], "crown.fill"),
        (["music", "spotify"], "music.note"),
        (["paint", "art"], "paintpalette.fill"),
    ]

    private static let genericSymbols = ["gamecontroller.fill", "play.square.fill", "app.fill", "cube.fill", "star.fill", "bolt.fill", "paintpalette.fill", "music.note"]

    static func symbol(for app: RemoteApp) -> String {
        if app.kind == .remoteInput { return "keyboard.fill" }
        if app.kind == .terminate { return "power" }
        let lower = app.name.lowercased()
        for entry in symbolMap where entry.keys.contains(where: { lower.contains($0) }) {
            return entry.symbol
        }
        return genericSymbols[abs(app.name.hashValue % genericSymbols.count)]
    }

    static func monogram(for app: RemoteApp) -> String {
        let words = app.name.split(whereSeparator: { $0 == " " || $0 == "-" || $0 == ":" }).map(String.init)
        if words.count >= 2 {
            return words.prefix(2).compactMap { $0.first }.map { String($0).uppercased() }.joined()
        }
        return String(app.name.prefix(2)).uppercased()
    }

    static func hasPictorialSymbol(for app: RemoteApp) -> Bool {
        if app.kind != .normal { return true }
        let lower = app.name.lowercased()
        return symbolMap.contains { entry in
            entry.keys.contains(where: { lower.contains($0) })
        }
    }
}

/// Uniform neutral tile with an accent-tinted glyph or monogram. `prominent`
/// switches to a filled accent tile with a white glyph (stream badges, hero art).
struct AppArtworkView: View {
    let app: RemoteApp
    var index: Int = 0
    var cornerRadius: CGFloat = 16
    var prominent: Bool = false

    @Environment(\.moonTheme) private var theme

    private var glyphTint: Color {
        if prominent { return .white }
        if app.kind == .terminate { return theme.danger }
        return theme.accent
    }

    private var tileFill: Color {
        if prominent { return theme.accentFill }
        return theme.isDark ? theme.cardBackground.opacity(0.62) : Color.white.opacity(0.72)
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(tileFill)
                if AppArtwork.hasPictorialSymbol(for: app) {
                    Image(systemName: AppArtwork.symbol(for: app))
                        .font(.system(size: min(w, h) * 0.40, weight: .medium))
                        .foregroundStyle(glyphTint)
                } else {
                    Text(AppArtwork.monogram(for: app))
                        .font(.system(size: min(w, h) * 0.32, weight: .bold, design: .rounded))
                        .foregroundStyle(glyphTint)
                }
            }
            .frame(width: w, height: h)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(prominent ? Color.white.opacity(0.14) : theme.cardBorder, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }
}

// MARK: - Formatting helpers

enum MoonFormat {
    static func relative(_ date: Date?, strings: Strings, now: Date = Date()) -> String {
        guard let date = date else { return strings.t("common.never") }
        let seconds = now.timeIntervalSince(date)
        if seconds < 90 { return strings.t("common.justNow") }
        if seconds < 3600 { return strings.f("common.minutesAgo", Int(seconds / 60)) }
        if seconds < 86_400 { return strings.f("common.hoursAgo", Int(seconds / 3600)) }
        return strings.f("common.daysAgo", Int(seconds / 86_400))
    }
}
