//
//  StreamWindow.swift
//  MoonArc for macOS
//
//  Stream window: live video (AVSampleBufferDisplayLayer) or the abstract demo
//  scene, a compact stats HUD, input capture and the pause / error / end overlay.
//

import SwiftUI
import AppKit
import AVFoundation
import CoreVideo

enum StreamWindowID {
    static let id = "stream"
}

// MARK: - Window host

struct StreamWindowHost: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var theme: MoonTheme {
        var t = MoonTheme(settings: model.settings, colorScheme: .dark, reduceMotion: reduceMotion)
        t.isDark = true
        return t
    }

    var body: some View {
        Group {
            if let session = model.streamSession, model.activeStream != nil {
                StreamScreen(session: session)
                    .id(session.request.id)
            } else {
                EmptyStreamView()
            }
        }
        .environment(\.moonTheme, theme)
        .environment(\.moonStrings, model.strings)
        .frame(minWidth: 860, minHeight: 540)
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }
}

struct EmptyStreamView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.moonTheme) private var theme

    var body: some View {
        ZStack {
            Color(hex: 0x0C0F14)
            VStack(spacing: 12) {
                BrandMark(size: 56)
                Text(model.strings.t("stream.empty.title"))
                    .font(.system(size: 19, weight: .semibold, design: theme.typography.design))
                    .foregroundStyle(.white)
                Text(model.strings.t("stream.empty.body"))
                    .font(.system(size: 13, weight: .regular, design: theme.typography.design))
                    .foregroundStyle(.white.opacity(0.65))
                    .multilineTextAlignment(.center)
                HStack(spacing: 8) {
                    MoonButton(title: model.strings.t("stream.empty.demo"), systemImage: "play.rectangle", kind: .primary) {
                        model.launchDemoStream(hostName: "MoonArc", appName: "Moonrise Meadow")
                    }
                    MoonButton(title: model.strings.t("add.close"), kind: .soft) { dismiss() }
                }
                .padding(.top, 4)
            }
            .padding(40)
        }
    }
}

// MARK: - Stream screen

struct StreamScreen: View {
    @ObservedObject var session: StreamSession
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.moonIsSnapshot) private var snapshot
    @Environment(\.dismiss) private var dismiss

    private var theme: MoonTheme {
        var t = MoonTheme(settings: model.settings, colorScheme: .dark, reduceMotion: reduceMotion)
        t.isDark = true
        return t
    }

    private var isConnecting: Bool {
        switch session.phase {
        case .preparing, .connecting: return true
        default: return false
        }
    }

    private var showHUD: Bool {
        session.phase == .streaming && !session.showOverlay
    }

    var body: some View {
        ZStack {
            Color.black
            backgroundLayer
            if showHUD {
                hud
                    .transition(.opacity)
            }
            if isConnecting {
                ConnectingView(session: session, theme: theme, onCancel: { closeStream() })
                    .transition(.opacity)
            }
            if (session.showOverlay || session.phase.isTerminal) && !isConnecting {
                StreamOverlayView(session: session, theme: theme, onClose: { closeStream() }, onDemo: { switchToDemo() })
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .preferredColorScheme(.dark)
        .onAppear { session.start() }
        .onDisappear { session.stop() }
        .animation(.easeInOut(duration: reduceMotion ? 0.01 : 0.2), value: session.showOverlay)
    }

    @ViewBuilder
    private var backgroundLayer: some View {
        if session.demoMode {
            DemoStreamScene()
                .ignoresSafeArea()
        } else {
            ZStack {
                Color.black
                StreamVideoView(session: session)
                    .opacity(session.videoReady ? 1 : 0)
                if session.phase == .streaming && !session.showOverlay {
                    StreamInputOverlay(session: session)
                }
            }
        }
    }

    // MARK: HUD

    private var hud: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                StageIconButton(systemName: "pause.fill", hint: session.strings.t("stream.paused") + " (Esc)") {
                    session.toggleOverlay()
                }
                HStack(spacing: 8) {
                    StreamAppBadge(request: session.request)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(session.request.appName)
                            .font(.system(size: 14, weight: .semibold, design: theme.typography.design))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(session.request.hostName)
                            .font(.system(size: 11.5, weight: .regular, design: theme.typography.design))
                            .foregroundStyle(.white.opacity(0.68))
                            .lineLimit(1)
                    }
                }
                StreamLiveBadge(isDemo: session.demoMode, theme: theme)
                    .padding(.top, 3)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 8) {
                    HStack(spacing: 8) {
                        if session.connectionQualityPoor {
                            Pill(text: session.strings.t("stream.hud.quality.poor"), systemImage: "wifi.exclamationmark", tint: theme.warning)
                                .environment(\.moonTheme, theme)
                        }
                        if session.hdrActive {
                            Pill(text: "HDR", tint: .white)
                                .environment(\.moonTheme, theme)
                        }
                        StageIconButton(systemName: "chart.bar.fill",
                                        hint: session.strings.t("stream.stats"),
                                        active: session.showStats) {
                            session.showStats.toggle()
                        }
                    }
                    if session.showStats {
                        StreamStatsCard(session: session, theme: theme, isSnapshot: snapshot)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, snapshot ? 16 : 10)
            Spacer(minLength: 0)
            HStack(alignment: .bottom) {
                Text(session.strings.t(session.demoMode ? "stream.demo.hint" : "stream.hint"))
                    .font(.system(size: 11, weight: .medium, design: theme.typography.design))
                    .foregroundStyle(.white.opacity(0.82))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.black.opacity(0.45)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
        }
    }

    // MARK: Actions

    private func closeStream() {
        session.stop()
        model.endActiveStream()
        dismiss()
    }

    private func switchToDemo() {
        model.launchDemoStream(hostName: session.request.hostName,
                               appName: session.request.appName,
                               hostID: session.host?.id)
    }
}

// MARK: - Video + input NSViews

final class StreamLayerNSView: NSView {
    let videoLayer = AVSampleBufferDisplayLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        let host = CALayer()
        host.backgroundColor = NSColor.black.cgColor
        layer = host
        videoLayer.backgroundColor = NSColor.black.cgColor
        videoLayer.videoGravity = .resizeAspect
        videoLayer.frame = bounds
        videoLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        host.addSublayer(videoLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        videoLayer.frame = bounds
        CATransaction.commit()
    }
}

struct StreamVideoView: NSViewRepresentable {
    let session: StreamSession

    func makeNSView(context: Context) -> StreamLayerNSView {
        let view = StreamLayerNSView(frame: .zero)
        session.attachVideoLayer(view.videoLayer)
        return view
    }

    func updateNSView(_ nsView: StreamLayerNSView, context: Context) {}
}

struct StreamInputOverlay: NSViewRepresentable {
    let session: StreamSession

    func makeNSView(context: Context) -> StreamInputView {
        let view = StreamInputView(frame: .zero)
        view.session = session
        session.attachInputView(view)
        return view
    }

    func updateNSView(_ nsView: StreamInputView, context: Context) {
        nsView.session = session
    }
}

final class StreamInputView: NSView {
    weak var session: StreamSession?
    private var mouseCaptured = false
    private var pressSent = false
    private var suppressJump = false
    private var trackingArea: NSTrackingArea?

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area = trackingArea { removeTrackingArea(area) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.activeInKeyWindow, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            endCapture()
        } else {
            window?.acceptsMouseMovedEvents = true
            window?.makeFirstResponder(self)
        }
    }

    // MARK: Capture

    private func beginCapture() {
        guard let session = session, session.phase == .streaming, !session.showOverlay else { return }
        window?.makeFirstResponder(self)
        mouseCaptured = true
        NSCursor.hide()
    }

    func endCapture() {
        guard mouseCaptured else { return }
        mouseCaptured = false
        pressSent = false
        NSCursor.unhide()
    }

    private func warpToCenterIfNeeded() {
        guard let window = window else { return }
        let p = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        let margin: CGFloat = 3
        guard p.x < margin || p.y < margin || p.x > bounds.width - margin || p.y > bounds.height - margin else { return }
        let cocoa = NSPoint(x: window.frame.midX, y: window.frame.midY)
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 900
        CGWarpMouseCursorPosition(CGPoint(x: cocoa.x, y: primaryHeight - cocoa.y))
        suppressJump = true
    }

    // MARK: Keyboard

    override func keyDown(with event: NSEvent) {
        if session?.handleKeyEvent(event, down: true) == true { return }
        super.keyDown(with: event)
    }

    override func keyUp(with event: NSEvent) {
        if session?.handleKeyEvent(event, down: false) == true { return }
        super.keyUp(with: event)
    }

    override func flagsChanged(with event: NSEvent) {
        if session?.handleFlagsChanged(event) == true { return }
        super.flagsChanged(with: event)
    }

    // MARK: Mouse

    override func mouseMoved(with event: NSEvent) {
        guard mouseCaptured else { return }
        if suppressJump { suppressJump = false; return }
        session?.handleMouseMove(deltaX: event.deltaX, deltaY: event.deltaY)
        warpToCenterIfNeeded()
    }

    override func mouseDragged(with event: NSEvent) {
        guard mouseCaptured else { return }
        if suppressJump { suppressJump = false; return }
        session?.handleMouseMove(deltaX: event.deltaX, deltaY: event.deltaY)
        warpToCenterIfNeeded()
    }

    // Motion while the right or middle button is held arrives through these events.
    override func rightMouseDragged(with event: NSEvent) {
        mouseDragged(with: event)
    }

    override func otherMouseDragged(with event: NSEvent) {
        mouseDragged(with: event)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        if !mouseCaptured {
            beginCapture()
            return
        }
        pressSent = true
        session?.handleMouseButton(0x01, down: true)
    }

    override func mouseUp(with event: NSEvent) {
        guard pressSent else { return }
        pressSent = false
        session?.handleMouseButton(0x01, down: false)
    }

    override func rightMouseDown(with event: NSEvent) {
        if !mouseCaptured { beginCapture(); return }
        session?.handleMouseButton(0x03, down: true)
    }

    override func rightMouseUp(with event: NSEvent) {
        session?.handleMouseButton(0x03, down: false)
    }

    private func mappedButton(_ number: Int) -> Int32 {
        switch number {
        case 2: return 0x02
        case 3: return 0x04
        case 4: return 0x05
        default: return 0x02
        }
    }

    override func otherMouseDown(with event: NSEvent) {
        session?.handleMouseButton(mappedButton(event.buttonNumber), down: true)
    }

    override func otherMouseUp(with event: NSEvent) {
        session?.handleMouseButton(mappedButton(event.buttonNumber), down: false)
    }

    override func scrollWheel(with event: NSEvent) {
        session?.handleScroll(deltaY: event.scrollingDeltaY, precise: event.hasPreciseScrollingDeltas)
    }
}

// MARK: - HUD pieces

struct StageIconButton: View {
    let systemName: String
    var hint: String = ""
    var active: Bool = false
    var size: CGFloat = 32
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(active ? Color.black : Color.white)
                .frame(width: size, height: size)
                .background(Circle().fill(active ? Color.white.opacity(0.94) : (hovering ? Color.white.opacity(0.24) : Color.black.opacity(0.45))))
                .overlay(Circle().strokeBorder(Color.white.opacity(active ? 0.0 : 0.16), lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleButtonStyle(scale: 0.94))
        .onHover { hovering = $0 }
        .help(hint)
        .accessibilityLabel(Text(hint.isEmpty ? systemName : hint))
    }
}

struct StreamAppBadge: View {
    let request: StreamRequest

    var body: some View {
        let app: RemoteApp = {
            var a = RemoteApp(id: request.appUUID ?? request.appName, appID: request.appID ?? "0", name: request.appName)
            if let uuid = request.appUUID { a.uuid = uuid }
            return a
        }()
        AppArtworkView(app: app, index: 0, cornerRadius: 8, prominent: true)
            .frame(width: 32, height: 32)
    }
}

struct StreamLiveBadge: View {
    let isDemo: Bool
    let theme: MoonTheme
    @Environment(\.moonStrings) private var strings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 5) {
            if isDemo {
                Text(strings.t("stream.demo.badge"))
                    .font(.system(size: 9.5, weight: .bold, design: theme.typography.design))
                    .tracking(0.8)
            } else {
                Circle().fill(Color.white).frame(width: 6, height: 6).opacity(pulse && !reduceMotion ? 0.35 : 1)
                Text(strings.t("stream.live.badge"))
                    .font(.system(size: 9.5, weight: .bold, design: theme.typography.design))
                    .tracking(0.8)
            }
        }
        .foregroundStyle(isDemo ? Color.black.opacity(0.85) : Color.white)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(isDemo ? Color.white.opacity(0.92) : Color(hex: 0xFF453A)))
        .onAppear { pulse = true }
        .animation(reduceMotion ? nil : .easeInOut(duration: 1.0).repeatForever(autoreverses: true), value: pulse)
    }
}

struct StreamStatsCard: View {
    @ObservedObject var session: StreamSession
    let theme: MoonTheme
    var isSnapshot: Bool = false

    var body: some View {
        let s = session.stats
        VStack(alignment: .leading, spacing: 5) {
            statRow("stream.hud.fps", String(format: "%.1f", s.fps))
            statRow("stream.hud.bitrate", String(format: "%.1f Mbps", s.bitrateMbps))
            statRow("stream.hud.latency", s.rttMs.map { "\($0) ms" } ?? "—")
            statRow("stream.hud.loss", String(format: "%.1f", s.lossPercent) + " %")
            statRow("stream.hud.resolution", "\(s.width)×\(s.height)")
            statRow("stream.hud.codec", s.codec)
            if s.isDemo {
                Text(session.strings.t("stream.hud.demoNote"))
                    .font(.system(size: 9.5, weight: .regular, design: theme.typography.design))
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.top, 2)
            }
        }
        .padding(10)
        .frame(width: 178)
        .background {
            ZStack {
                if !isSnapshot {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.ultraThinMaterial)
                }
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black.opacity(0.55))
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(accessibilitySummary))
    }

    private func statRow(_ key: String, _ value: String) -> some View {
        HStack(spacing: 8) {
            Text(session.strings.t(key))
                .font(.system(size: 10.5, weight: .regular, design: theme.typography.design))
                .foregroundStyle(.white.opacity(0.62))
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
    }

    private var accessibilitySummary: String {
        let s = session.stats
        return String(format: "%@ %.1f, %@ %.1f Mbps, %@ %@",
                      session.strings.t("stream.hud.fps"), s.fps,
                      session.strings.t("stream.hud.bitrate"), s.bitrateMbps,
                      session.strings.t("stream.hud.latency"), s.rttMs.map { "\($0) ms" } ?? "N/A")
    }
}

// MARK: - Connecting view

struct ConnectingView: View {
    @ObservedObject var session: StreamSession
    let theme: MoonTheme
    let onCancel: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.moonIsSnapshot) private var snapshot

    var body: some View {
        let app: RemoteApp = {
            var a = RemoteApp(id: session.request.appUUID ?? session.request.appName, appID: session.request.appID ?? "0", name: session.request.appName)
            if let uuid = session.request.appUUID { a.uuid = uuid }
            return a
        }()
        ZStack {
            LinearGradient(colors: [Color(hex: 0x0C0F14), Color(hex: 0x121A28), Color(hex: 0x0A0D12)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 14) {
                AppArtworkView(app: app, index: 0, cornerRadius: 12, prominent: true)
                    .frame(width: 84, height: 126)
                    .shadow(color: Color.black.opacity(0.35), radius: 12, x: 0, y: 6)
                VStack(spacing: 4) {
                    Text(session.request.appName)
                        .font(.system(size: 22, weight: .semibold, design: theme.typography.design))
                        .foregroundStyle(.white)
                    Text(session.request.hostName)
                        .font(.system(size: 12.5, weight: .regular, design: theme.typography.design))
                        .foregroundStyle(.white.opacity(0.65))
                }
                HStack(spacing: 7) {
                    if snapshot {
                        Image(systemName: "circle.dotted")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white.opacity(0.8))
                    } else {
                        ProgressView().controlSize(.small).tint(.white)
                    }
                    Text(stageText)
                        .font(.system(size: 12.5, weight: .medium, design: theme.typography.design))
                        .foregroundStyle(.white.opacity(0.88))
                }
                .padding(.top, 2)
                MoonButton(title: session.strings.t("add.cancel"), kind: .soft, compact: true, action: onCancel)
                    .environment(\.moonTheme, theme)
                Text(session.strings.t(session.demoMode ? "stream.demo.subtitle" : "stream.hint"))
                    .font(.system(size: 11, weight: .regular, design: theme.typography.design))
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.top, 2)
            }
            .padding(30)
        }
    }

    private var stageText: String {
        switch session.phase {
        case .preparing:
            return session.strings.t("stream.stage.discovering")
        case .connecting(let stage):
            return streamStageLabel(stage, strings: session.strings)
        default:
            return session.strings.t("stream.stage.connecting")
        }
    }
}

func streamStageLabel(_ stage: Int32, strings: Strings) -> String {
    switch Int(stage) {
    case Int(STAGE_RTSP_HANDSHAKE): return strings.t("stream.stage.rtsp")
    case Int(STAGE_CONTROL_STREAM_INIT), Int(STAGE_CONTROL_STREAM_START): return strings.t("stream.stage.control")
    case Int(STAGE_VIDEO_STREAM_INIT), Int(STAGE_VIDEO_STREAM_START): return strings.t("stream.stage.video")
    case Int(STAGE_AUDIO_STREAM_INIT), Int(STAGE_AUDIO_STREAM_START): return strings.t("stream.stage.audio")
    case Int(STAGE_INPUT_STREAM_INIT), Int(STAGE_INPUT_STREAM_START): return strings.t("stream.stage.input")
    case Int(STAGE_PLATFORM_INIT), Int(STAGE_NAME_RESOLUTION): return strings.t("stream.stage.connecting")
    default: return strings.t("stream.stage.discovering")
    }
}

// MARK: - Pause / error / end overlay

struct StreamOverlayView: View {
    @ObservedObject var session: StreamSession
    let theme: MoonTheme
    let onClose: () -> Void
    let onDemo: () -> Void

    @EnvironmentObject private var model: AppModel
    @Environment(\.moonIsSnapshot) private var snapshot
    @State private var feedback: String?

    private enum Kind { case paused, failed, ended }

    private var kind: Kind {
        switch session.phase {
        case .failed: return .failed
        case .ended: return .ended
        default: return .paused
        }
    }

    private var titleText: String {
        switch kind {
        case .paused: return session.strings.t("stream.paused")
        case .failed: return session.strings.t("stream.error.title")
        case .ended: return session.strings.t("stream.ended")
        }
    }

    private var messageText: String? {
        switch session.phase {
        case .failed(let message): return session.strings.f("stream.error.body", message)
        case .ended(let reason): return reason ?? session.strings.t("stream.terminated")
        default: return session.strings.t("stream.paused.body")
        }
    }

    private var iconName: String {
        switch kind {
        case .paused: return "pause.fill"
        case .failed: return "exclamationmark.triangle.fill"
        case .ended: return "checkmark.circle.fill"
        }
    }

    private var iconTint: Color {
        switch kind {
        case .paused: return theme.accent
        case .failed: return theme.danger
        case .ended: return theme.success
        }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.opacity(0.66).ignoresSafeArea()
                MoonScroll {
                    card
                        .padding(20)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: geo.size.height, alignment: .center)
                }
            }
        }
        .environment(\.moonTheme, theme)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.fill).frame(width: 38, height: 38)
                    Image(systemName: iconName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(iconTint)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(titleText)
                        .font(.system(size: 17, weight: .semibold, design: theme.typography.design))
                        .foregroundStyle(theme.label)
                    Text(verbatim: session.request.appName + " · " + session.request.hostName)
                        .font(.system(size: 12, weight: .regular, design: theme.typography.design))
                        .foregroundStyle(theme.secondaryLabel)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                StreamLiveBadge(isDemo: session.demoMode, theme: theme)
                    .environment(\.moonStrings, session.strings)
            }

            if let message = messageText {
                Text(message)
                    .font(.system(size: 12.5, weight: .regular, design: theme.typography.design))
                    .foregroundStyle(theme.secondaryLabel)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            statsGrid

            if kind == .paused {
                apolloSection
            }

            if let note = feedback {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11.5, weight: .medium)).foregroundStyle(theme.success)
                    Text(note)
                        .font(.system(size: 11.5, weight: .medium, design: theme.typography.design))
                        .foregroundStyle(theme.label)
                }
            }

            buttons
        }
        .padding(18)
        .frame(maxWidth: 440)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(theme.cardBackground)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.cardBorder, lineWidth: 1))
                .shadow(color: Color.black.opacity(0.35), radius: 20, x: 0, y: 10)
        )
    }

    private var statsGrid: some View {
        let s = session.stats
        let items: [(String, String, String)] = [
            ("stream.hud.fps", String(format: "%.1f", s.fps), "speedometer"),
            ("stream.hud.bitrate", String(format: "%.1f Mbps", s.bitrateMbps), "waveform"),
            ("stream.hud.latency", s.rttMs.map { "\($0) ms" } ?? "—", "timer"),
            ("stream.hud.loss", String(format: "%.1f", s.lossPercent) + " %", "antenna.radiowaves.left.and.right")
        ]
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(spacing: 7) {
                    Image(systemName: item.2)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(theme.secondaryLabel)
                        .frame(width: 16)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(session.strings.t(item.0))
                            .font(.system(size: 9.5, weight: .medium, design: theme.typography.design))
                            .foregroundStyle(theme.secondaryLabel)
                            .lineLimit(1)
                        Text(item.1)
                            .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(theme.label)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.fill))
            }
        }
    }

    @ViewBuilder
    private var apolloSection: some View {
        if !session.demoMode, let host = session.host, host.permissionKnown {
            let commands = host.permittedServerCommands
            if !commands.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(session.strings.t("apps.commands"))
                        .font(.system(size: 11.5, weight: .semibold, design: theme.typography.design))
                        .foregroundStyle(theme.secondaryLabel)
                    FlowLayout(spacing: 6) {
                        ForEach(Array(commands.enumerated()), id: \.offset) { index, command in
                            MoonButton(title: command, systemImage: "play.fill", kind: .soft, compact: true) {
                                if session.sendServerCommand(index) {
                                    feedback = session.strings.f("toast.commandSentName", command)
                                } else {
                                    feedback = session.strings.t("apps.commands.needSession")
                                }
                            }
                        }
                    }
                }
            }
            if host.canSetClipboard || host.canReadClipboard {
                HStack(spacing: 6) {
                    Text(session.strings.t("apps.clipboard"))
                        .font(.system(size: 11.5, weight: .semibold, design: theme.typography.design))
                        .foregroundStyle(theme.secondaryLabel)
                    Spacer()
                    MoonButton(title: session.strings.t("apps.clipboard.send"), systemImage: "arrow.up.doc", kind: .soft, compact: true) {
                        Task {
                            let ok = await model.sendClipboard(to: host.id)
                            feedback = session.strings.t(ok ? "toast.clipboardSent" : "toast.clipboardDenied")
                        }
                    }
                    MoonButton(title: session.strings.t("apps.clipboard.fetch"), systemImage: "arrow.down.doc", kind: .soft, compact: true) {
                        Task {
                            let ok = await model.fetchClipboard(from: host.id)
                            feedback = session.strings.t(ok ? "toast.clipboardFetched" : "toast.clipboardDenied")
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var buttons: some View {
        HStack(spacing: 8) {
            switch kind {
            case .paused:
                MoonButton(title: session.strings.t("stream.resume"), systemImage: "play.fill", kind: .primary) {
                    session.setOverlay(false)
                }
                MoonButton(title: session.strings.t("stream.end"), kind: .soft) {
                    onClose()
                }
                Spacer()
                Button {
                    session.showStats.toggle()
                } label: {
                    Label(session.strings.t("stream.stats"), systemImage: session.showStats ? "chart.bar.fill" : "chart.bar")
                        .font(.system(size: 11.5, weight: .medium, design: theme.typography.design))
                        .foregroundStyle(theme.secondaryLabel)
                }
                .buttonStyle(.plain)
            case .failed:
                MoonButton(title: session.strings.t("stream.error.retry"), systemImage: "arrow.clockwise", kind: .primary) {
                    feedback = nil
                    session.retry()
                }
                if !session.demoMode {
                    MoonButton(title: session.strings.t("stream.error.demo"), systemImage: "play.rectangle", kind: .soft) {
                        onDemo()
                    }
                }
                Spacer()
                MoonButton(title: session.strings.t("stream.error.close"), kind: .ghost) {
                    onClose()
                }
            case .ended:
                MoonButton(title: session.strings.t("stream.reconnect"), systemImage: "arrow.clockwise", kind: .primary) {
                    feedback = nil
                    session.retry()
                }
                if !session.demoMode {
                    MoonButton(title: session.strings.t("stream.error.demo"), systemImage: "play.rectangle", kind: .soft) {
                        onDemo()
                    }
                }
                Spacer()
                MoonButton(title: session.strings.t("stream.end"), kind: .soft) {
                    onClose()
                }
            }
        }
    }
}
