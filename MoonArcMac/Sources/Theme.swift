//
//  Theme.swift
//  MoonArc for macOS
//
//  Design tokens: neutral light/dark surfaces, one indigo accent, semantic
//  text colors, SF Rounded typography by default, and the MoonArc identity
//  values (moonrise gradient, cover-art palette, arc-ring sweep).
//

import SwiftUI
import AppKit

// MARK: - Settings enums

enum TypographyKind: String, Codable, CaseIterable, Identifiable {
    case rounded
    case classic
    case serif
    var id: String { rawValue }

    var design: Font.Design {
        switch self {
        case .rounded: return .rounded
        case .classic: return .default
        case .serif: return .serif
        }
    }
}

enum AppearanceMode: String, Codable, CaseIterable, Identifiable {
    case system
    case light
    case dark
    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

// MARK: - Color primitives

struct RGBA: Equatable, Hashable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double

    init(r: Double, g: Double, b: Double, a: Double = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }

    init(hex: UInt32, alpha: Double = 1) {
        self.r = Double((hex >> 16) & 0xFF) / 255.0
        self.g = Double((hex >> 8) & 0xFF) / 255.0
        self.b = Double(hex & 0xFF) / 255.0
        self.a = alpha
    }

    init(white: Double, alpha: Double = 1) {
        self.init(r: white, g: white, b: white, a: alpha)
    }

    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }

    var nsColor: NSColor {
        NSColor(srgbRed: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: CGFloat(a))
    }

    func withAlpha(_ alpha: Double) -> RGBA {
        RGBA(r: r, g: g, b: b, a: alpha)
    }

    /// Flattens translucent colors onto an opaque base (for contrast checks).
    func composited(over base: RGBA) -> RGBA {
        let outA = a + base.a * (1 - a)
        guard outA > 0 else { return RGBA(r: 0, g: 0, b: 0, a: 0) }
        return RGBA(r: (r * a + base.r * base.a * (1 - a)) / outA,
                    g: (g * a + base.g * base.a * (1 - a)) / outA,
                    b: (b * a + base.b * base.a * (1 - a)) / outA,
                    a: outA)
    }

    /// WCAG relative luminance.
    var luminance: Double {
        func lin(_ c: Double) -> Double {
            c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    /// WCAG contrast ratio against another opaque color.
    func contrast(with other: RGBA) -> Double {
        let l1 = luminance, l2 = other.luminance
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255.0,
                  green: Double((hex >> 8) & 0xFF) / 255.0,
                  blue: Double(hex & 0xFF) / 255.0,
                  opacity: alpha)
    }
}

// MARK: - Tokens

enum ThemeToken: Int, CaseIterable {
    case windowBackground
    case cardBackground
    case cardBorder
    case separator
    case label
    case secondaryLabel
    case tertiaryLabel
    case accent
    case accentFill
    case onAccent
    case fill
    case fillStrong
    case selectedSegment
    case success
    case warning
    case danger
    case scrim
}

// MARK: - Token tables

enum ThemeTables {
    private static func table(_ hexes: [(UInt32, Double)]) -> [RGBA] {
        hexes.map { RGBA(hex: $0.0, alpha: $0.1) }
    }

    static let light = table([
        (0xECECEE, 1),          // windowBackground
        (0xFFFFFF, 1),          // cardBackground
        (0x000000, 0.10),       // cardBorder
        (0x000000, 0.12),       // separator
        (0x1D1D1F, 1),          // label
        (0x636366, 1),          // secondaryLabel
        (0x8A8A8E, 1),          // tertiaryLabel
        (0x4F4BE6, 1),          // accent
        (0x4F4BE6, 1),          // accentFill
        (0xFFFFFF, 1),          // onAccent
        (0x787880, 0.14),       // fill
        (0x787880, 0.24),       // fillStrong
        (0xFFFFFF, 1),          // selectedSegment
        (0x197A33, 1),          // success (AA as text on window and card)
        (0xA95400, 1),          // warning
        (0xD70015, 1),          // danger
        (0x000000, 0.35)        // scrim
    ])

    static let lightHighContrast = table([
        (0xECECEE, 1),
        (0xFFFFFF, 1),
        (0x000000, 0.28),
        (0x000000, 0.34),
        (0x000000, 1),
        (0x3A3A3C, 1),
        (0x545458, 1),
        (0x3730A3, 1),
        (0x3730A3, 1),
        (0xFFFFFF, 1),
        (0x787880, 0.20),
        (0x787880, 0.32),
        (0xFFFFFF, 1),
        (0x146B2C, 1),
        (0x7A3B00, 1),
        (0xA50E15, 1),
        (0x000000, 0.50)
    ])

    static let dark = table([
        (0x1C1C1E, 1),          // windowBackground
        (0x2C2C2E, 1),          // cardBackground
        (0xFFFFFF, 0.10),       // cardBorder
        (0xFFFFFF, 0.12),       // separator
        (0xF5F5F7, 1),          // label
        (0xA1A1A6, 1),          // secondaryLabel
        (0x7C7C82, 1),          // tertiaryLabel
        (0x9DA1FF, 1),          // accent
        (0x5B5FEF, 1),          // accentFill
        (0xFFFFFF, 1),          // onAccent
        (0x787880, 0.32),       // fill
        (0x787880, 0.46),       // fillStrong
        (0x636366, 1),          // selectedSegment
        (0x30D158, 1),          // success
        (0xFF9F0A, 1),          // warning
        (0xFF453A, 1),          // danger
        (0x000000, 0.55)        // scrim
    ])

    static let darkHighContrast = table([
        (0x121214, 1),
        (0x232326, 1),
        (0xFFFFFF, 0.24),
        (0xFFFFFF, 0.28),
        (0xFFFFFF, 1),
        (0xD9D9DE, 1),
        (0xB5B5BB, 1),
        (0xC3C6FF, 1),
        (0x4A4EDB, 1),
        (0xFFFFFF, 1),
        (0x787880, 0.42),
        (0x787880, 0.58),
        (0x6B6B70, 1),
        (0x4CE07A, 1),
        (0xFFB347, 1),
        (0xFF6961, 1),
        (0x000000, 0.70)
    ])

    static func tokens(isDark: Bool, highContrast: Bool) -> [RGBA] {
        if isDark { return highContrast ? darkHighContrast : dark }
        return highContrast ? lightHighContrast : light
    }
}

// MARK: - Brand identity

/// Identity values shared with the iOS and tvOS apps. Pure data and math so
/// the views in Components.swift stay thin.
enum MoonBrand {
    /// Moonrise gradient stops: indigo -> violet -> warm peach-orange.
    static let moonriseHexes: [UInt32] = [0x5B5FEF, 0xA070FF, 0xFFB08A]

    static var moonrise: [Color] { moonriseHexes.map { Color(hex: $0) } }

    /// Cover-art colour pairs: (top-trailing, bottom-leading).
    static let coverPairs: [(top: UInt32, bottom: UInt32)] = [
        (top: 0x5B5FEF, bottom: 0x2B1F7A),
        (top: 0x9B6CFF, bottom: 0x3A1C8C),
        (top: 0xE0569B, bottom: 0x6A1B5E),
        (top: 0xFF8A5C, bottom: 0x9C2F3F),
        (top: 0xE9A23B, bottom: 0x8A4A12),
        (top: 0x2FB58A, bottom: 0x0E5A55),
        (top: 0x2AA7C9, bottom: 0x144A8A),
        (top: 0x4C8DFF, bottom: 0x1E2F8F),
        (top: 0x7C8AA5, bottom: 0x2B3447),
        (top: 0xC46BD8, bottom: 0x4B2A91)
    ]

    /// FNV-1a 32-bit hash of the lowercased UTF-8 name.
    static func fnv1a(_ name: String) -> UInt32 {
        var hash: UInt32 = 2166136261
        for byte in name.lowercased().utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 16777619
        }
        return hash
    }

    static func coverIndex(for name: String) -> Int {
        Int(fnv1a(name) % UInt32(coverPairs.count))
    }

    static func coverPair(for name: String) -> (top: UInt32, bottom: UInt32) {
        coverPairs[coverIndex(for: name)]
    }

    /// Initials for generated cover art: first letters of the first two words,
    /// uppercased; a single letter when the name is one word.
    static func initials(for name: String) -> String {
        let words = name.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" })
        let letters = words.prefix(2).compactMap { $0.first }.map { String($0).uppercased() }
        return letters.joined()
    }

    /// Arc-ring sweep (0...1) for a latency: full at <= 10 ms, a quarter at
    /// >= 120 ms, linear in between, 0.6 when the latency is unknown.
    static func arcSweep(latencyMs: Int?) -> Double {
        guard let latency = latencyMs else { return 0.6 }
        if latency <= 10 { return 1.0 }
        if latency >= 120 { return 0.25 }
        return 1.0 - 0.75 * (Double(latency - 10) / 110.0)
    }
}

// MARK: - Resolved theme

struct MoonTheme: Equatable {
    var isDark: Bool = false
    var highContrast: Bool = false
    var typography: TypographyKind = .rounded
    var reduceMotion: Bool = false

    static let preview = MoonTheme(isDark: false, highContrast: false, typography: .rounded, reduceMotion: false)
    static let previewDark = MoonTheme(isDark: true, highContrast: false, typography: .rounded, reduceMotion: false)

    init(isDark: Bool = false, highContrast: Bool = false, typography: TypographyKind = .rounded, reduceMotion: Bool = false) {
        self.isDark = isDark
        self.highContrast = highContrast
        self.typography = typography
        self.reduceMotion = reduceMotion
    }

    init(settings: AppSettings, colorScheme: ColorScheme, reduceMotion: Bool = false) {
        let dark: Bool
        switch settings.appearance {
        case .system: dark = (colorScheme == .dark)
        case .light: dark = false
        case .dark: dark = true
        }
        self.init(isDark: dark, highContrast: settings.highContrast, typography: settings.typography, reduceMotion: reduceMotion)
    }

    var tokens: [RGBA] { ThemeTables.tokens(isDark: isDark, highContrast: highContrast) }
    func rgba(_ token: ThemeToken) -> RGBA { tokens[token.rawValue] }
    func color(_ token: ThemeToken) -> Color { rgba(token).color }

    var windowBackground: Color { color(.windowBackground) }
    var cardBackground: Color { color(.cardBackground) }
    var cardBorder: Color { color(.cardBorder) }
    var separator: Color { color(.separator) }
    var label: Color { color(.label) }
    var secondaryLabel: Color { color(.secondaryLabel) }
    var tertiaryLabel: Color { color(.tertiaryLabel) }
    var accent: Color { color(.accent) }
    var accentFill: Color { color(.accentFill) }
    var onAccent: Color { color(.onAccent) }
    var fill: Color { color(.fill) }
    var fillStrong: Color { color(.fillStrong) }
    var selectedSegment: Color { color(.selectedSegment) }
    var success: Color { color(.success) }
    var warning: Color { color(.warning) }
    var danger: Color { color(.danger) }
    var scrim: Color { color(.scrim) }

    /// Subtle card shadow (light mode only; macOS dark cards stay flat).
    var cardShadow: Color {
        Color.black.opacity(isDark ? 0.0 : 0.06)
    }

    /// Hover wash for rows and tiles.
    var hoverFill: Color { color(.fill) }

    var fontDesign: Font.Design { typography.design }
}

// MARK: - Environment

private struct MoonThemeKey: EnvironmentKey {
    static let defaultValue = MoonTheme.preview
}

extension EnvironmentValues {
    var moonTheme: MoonTheme {
        get { self[MoonThemeKey.self] }
        set { self[MoonThemeKey.self] = newValue }
    }
}
