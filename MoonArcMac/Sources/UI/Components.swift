//
//  Components.swift
//  MoonArc for macOS
//
//  Controls and identity pieces: buttons, badges, segmented pickers, switches,
//  the brand mark, the arc ring around PC avatars and generated cover art.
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
        let radius = size * 0.28
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(theme.fill)
            if let emoji = emoji, !emoji.isEmpty {
                Text(emoji)
                    .font(.system(size: size * 0.48))
            } else {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.44, weight: .medium))
                    .foregroundStyle(theme.label)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Arc ring

/// The MoonArc signature: a thin ring that starts bottom-left and sweeps
/// clockwise. The neutral track is always drawn; when the PC is online the
/// swept part uses the moonrise gradient and its length encodes latency.
struct ArcRing: View {
    var online: Bool
    var latencyMs: Int? = nil
    var lineWidth: CGFloat = 2.5

    @Environment(\.moonTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var sweep: Double {
        online ? MoonBrand.arcSweep(latencyMs: latencyMs) : 0
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(theme.label.opacity(theme.highContrast ? 0.28 : 0.14), lineWidth: lineWidth)
            if online {
                // Drawn from 3 o'clock, then rotated so it starts bottom-left.
                // The gradient is declared in the unrotated space: trailing ->
                // leading becomes bottom-left -> top-right once rotated.
                Circle()
                    .trim(from: 0, to: CGFloat(sweep))
                    .stroke(LinearGradient(colors: MoonBrand.moonrise, startPoint: .trailing, endPoint: .leading),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(135))
                    .animation(reduceMotion || theme.reduceMotion ? nil : .easeOut(duration: 0.5), value: sweep)
            }
        }
        .padding(lineWidth / 2)
        .accessibilityHidden(true)
    }
}

/// PC avatar inside its arc ring. `size` is the outer diameter of the ring.
struct RingedHostAvatar: View {
    let host: Host
    var size: CGFloat = 52

    var body: some View {
        let lineWidth = max(2, size * 0.05)
        ZStack {
            ArcRing(online: host.online, latencyMs: host.latencyMs, lineWidth: lineWidth)
            HostAvatarView(host: host, size: size * 0.64)
        }
        .frame(width: size, height: size)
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
    /// Tools rather than titles: their symbol says more than initials would.
    private static let utilitySymbols: [(keys: [String], symbol: String)] = [
        (["remote input", "remote desktop"], "keyboard.fill"),
        (["terminate"], "power"),
        (["steam"], "gamecontroller.fill"),
        (["desktop"], "menubar.dock.rectangle"),
        (["playnite"], "square.stack.3d.up.fill"),
        (["retroarch", "emulator"], "arcade.stick.console.fill")
    ]

    /// Symbol drawn on generated cover art, or nil when the initials are used.
    static func coverSymbol(for app: RemoteApp) -> String? {
        if app.kind == .remoteInput { return "keyboard.fill" }
        if app.kind == .terminate { return "power" }
        let lower = app.name.lowercased()
        for entry in utilitySymbols where entry.keys.contains(where: { lower.contains($0) }) {
            return entry.symbol
        }
        return nil
    }
}

/// Generated poster for an app without box art: a two-colour diagonal
/// gradient picked from the name, one thin arc and the initials (or a symbol)
/// set bottom-leading in white.
struct CoverArt: View {
    let name: String
    var symbol: String? = nil
    var cornerRadius: CGFloat = 12

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let side = min(w, h)
            let pair = MoonBrand.coverPair(for: name)
            let arcRadius = side * 0.78
            let discRadius = arcRadius * 0.62
            let center = CGPoint(x: w * 0.92, y: h * 0.96)
            let inset = max(4, side * 0.10)
            let portrait = h > w * 1.15
            ZStack(alignment: .bottomLeading) {
                LinearGradient(colors: [Color(hex: pair.top), Color(hex: pair.bottom)],
                               startPoint: .topTrailing, endPoint: .bottomLeading)
                Circle()
                    .fill(Color.white.opacity(0.07))
                    .frame(width: discRadius * 2, height: discRadius * 2)
                    .position(x: center.x, y: center.y)
                Circle()
                    .stroke(Color.white.opacity(0.22), lineWidth: max(1, side * 0.01))
                    .frame(width: arcRadius * 2, height: arcRadius * 2)
                    .position(x: center.x, y: center.y)
                Group {
                    if let symbol = symbol {
                        Image(systemName: symbol)
                            .font(.system(size: side * (portrait ? 0.26 : 0.40), weight: .bold))
                    } else {
                        Text(MoonBrand.initials(for: name))
                            .font(.system(size: side * (portrait ? 0.30 : 0.38), weight: .heavy, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                    }
                }
                .foregroundStyle(Color.white)
                .padding(.leading, inset)
                .padding(.bottom, inset * 0.8)
            }
            .frame(width: w, height: h)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
        .accessibilityHidden(true)
    }
}

/// Artwork for an app. The macOS model carries no box art yet, so this is
/// always the generated cover; `index` and `prominent` are kept for call sites.
struct AppArtworkView: View {
    let app: RemoteApp
    var index: Int = 0
    var cornerRadius: CGFloat = 12
    var prominent: Bool = false

    @Environment(\.moonTheme) private var theme

    var body: some View {
        CoverArt(name: app.name, symbol: AppArtwork.coverSymbol(for: app), cornerRadius: cornerRadius)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(theme.isDark || prominent ? 0.10 : 0), lineWidth: 1)
            )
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
