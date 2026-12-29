//
//  Backgrounds.swift
//  MoonArc for macOS
//
//  System materials, the standard grouped-card surface and snapshot helpers.
//

import SwiftUI
import AppKit

// MARK: - Snapshot environment

private struct MoonIsSnapshotKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var moonIsSnapshot: Bool {
        get { self[MoonIsSnapshotKey.self] }
        set { self[MoonIsSnapshotKey.self] = newValue }
    }
}

// MARK: - Visual effect (NSVisualEffectView)

struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .sidebar
    var blending: NSVisualEffectView.BlendingMode = .behindWindow
    var state: NSVisualEffectView.State = .followsWindowActiveState

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blending
        view.state = state
        view.isEmphasized = false
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blending
        nsView.state = state
    }
}

// MARK: - Grouped card surface

struct SurfaceCardModifier: ViewModifier {
    @Environment(\.moonTheme) private var theme
    var cornerRadius: CGFloat = 12

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(shape.fill(theme.cardBackground))
            .overlay(shape.strokeBorder(theme.cardBorder, lineWidth: 1))
            .clipShape(shape)
            .shadow(color: theme.cardShadow, radius: 5, x: 0, y: 2)
    }
}

extension View {
    /// Standard grouped content surface: card background, hairline border, 12 pt radius.
    func surfaceCard(cornerRadius: CGFloat = 12) -> some View {
        modifier(SurfaceCardModifier(cornerRadius: cornerRadius))
    }

    /// Full-window background color for detail panes and sheets.
    func windowSurface(_ theme: MoonTheme) -> some View {
        background(theme.windowBackground.ignoresSafeArea())
    }
}

// MARK: - Snapshot-friendly scroll container

/// ScrollView that degrades to a plain stack for offscreen snapshots
/// (NSScrollView-backed containers do not render inside ImageRenderer).
struct MoonScroll<Content: View>: View {
    var axes: Axis.Set = .vertical
    @ViewBuilder var content: () -> Content
    @Environment(\.moonIsSnapshot) private var snapshot

    var body: some View {
        if snapshot {
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            ScrollView(axes, showsIndicators: true) {
                content()
            }
        }
    }
}

/// Horizontal ScrollView that degrades to a clipped row for offscreen snapshots.
struct MoonHScroll<Content: View>: View {
    var height: CGFloat = 32
    @ViewBuilder var content: () -> Content
    @Environment(\.moonIsSnapshot) private var snapshot

    var body: some View {
        if snapshot {
            GeometryReader { geo in
                HStack(spacing: 0) {
                    content()
                    Spacer(minLength: 0)
                }
                .frame(width: geo.size.width, alignment: .leading)
                .clipped()
            }
            .frame(height: height)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                content()
            }
        }
    }
}
