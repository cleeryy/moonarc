//
//  StreamSession.swift
//  MoonArc for macOS
//
//  UI-facing stream controller. Live mode: probes the host, requests
//  /launch or /resume, starts a StreamEngine and exposes stats + input.
//  Demo mode: a timed, synthetic session (clearly badged) that drives the
//  same stream UI without any PC.
//

import Foundation
import SwiftUI
import AVFoundation
import AppKit

enum StreamPhase: Equatable {
    case idle
    case preparing
    case connecting(stage: Int32)
    case streaming
    case failed(String)
    case ended(String?)

    var isTerminal: Bool {
        switch self {
        case .failed, .ended: return true
        default: return false
        }
    }
}

struct StreamStats: Equatable {
    var fps: Double = 0
    var bitrateMbps: Double = 0
    var rttMs: Int? = nil
    var lossPercent: Double = 0
    var frames: UInt64 = 0
    var width: Int = 0
    var height: Int = 0
    var codec: String = "—"
    var pending: Int = 0
    var connected: Bool = false
    var isDemo: Bool = false
    var hostLabel: String = ""
}

@MainActor
final class StreamSession: ObservableObject {
    let request: StreamRequest
    let host: Host?
    let settings: AppSettings
    let strings: Strings
    let demoMode: Bool

    @Published private(set) var phase: StreamPhase = .idle
    @Published private(set) var stats: StreamStats
    @Published var showOverlay: Bool = false
    @Published var showStats: Bool
    @Published var hdrActive: Bool = false
    @Published var connectionQualityPoor: Bool = false
    @Published var videoReady: Bool = false
    @Published var hudHidden: Bool = false

    private var engine: StreamEngine?
    private var pendingLayer: AVSampleBufferDisplayLayer?
    weak var inputView: StreamInputView?
    private var gamepad: GamepadManager?
    private var startTask: Task<Void, Never>?
    private var demoTask: Task<Void, Never>?
    private var timer: Timer?
    private var hasStarted = false
    private(set) var isStopped = false

    // Stats sampling state
    private var lastTick = Date()
    private var lastFrames: UInt64 = 0
    private var lastRTPSample: RTP_VIDEO_STATS?
    private var lastBytes: UInt32 = 0
    private var lastPackets: UInt32 = 0
    private var lastFecFailed: UInt32 = 0
    private var lastFpsSmooth: Double = 0
    private var demoStart = Date()

    init(request: StreamRequest, host: Host?, settings: AppSettings) {
        self.request = request
        self.host = host
        self.settings = settings
        self.strings = Strings(language: settings.language)
        self.demoMode = request.demo || host == nil || (host?.isDemo ?? false)
        self.showStats = settings.statisticsOverlay
        var initial = StreamStats()
        initial.isDemo = demoMode
        initial.width = Int(settings.resolution.width)
        initial.height = Int(settings.resolution.height)
        initial.codec = "—"
        initial.hostLabel = request.hostName
        self.stats = initial
    }

    // MARK: Lifecycle

    func start() {
        if isStopped {
            // Window was closed and re-opened: start a fresh session.
            teardown()
            isStopped = false
            hasStarted = false
            phase = .idle
            videoReady = false
            showOverlay = false
        }
        guard !hasStarted else { return }
        hasStarted = true
        isStopped = false
        lastTick = Date()
        lastFrames = 0
        lastRTPSample = nil
        lastFpsSmooth = 0
        startTimer()
        if demoMode {
            startDemo()
        } else {
            startLive()
        }
    }

    func retry() {
        teardown()
        phase = .idle
        videoReady = false
        showOverlay = false
        var fresh = StreamStats()
        fresh.isDemo = demoMode
        fresh.width = Int(settings.resolution.width)
        fresh.height = Int(settings.resolution.height)
        fresh.codec = "—"
        fresh.hostLabel = request.hostName
        stats = fresh
        hasStarted = false
        start()
    }

    func stop() {
        guard !isStopped else { return }
        isStopped = true
        teardown()
    }

    private func teardown() {
        startTask?.cancel(); startTask = nil
        demoTask?.cancel(); demoTask = nil
        timer?.invalidate(); timer = nil
        teardownInput()
        engine?.onEvent = nil
        engine?.stop()
        engine = nil
    }

    func toggleOverlay() {
        showOverlay.toggle()
        if showOverlay {
            releaseAllKeys()
            inputView?.endCapture()
        }
    }

    func setOverlay(_ visible: Bool) {
        showOverlay = visible
        if visible {
            releaseAllKeys()
            inputView?.endCapture()
        }
    }

    // MARK: Video layer / input view

    func attachVideoLayer(_ layer: AVSampleBufferDisplayLayer) {
        pendingLayer = layer
        engine?.video.attach(layer: layer)
    }

    func attachInputView(_ view: StreamInputView) {
        inputView = view
    }

    private func installInputIfNeeded() {
        guard let engine = engine else { return }
        if gamepad == nil, settings.gamepadEnabled {
            gamepad = GamepadManager(engine: engine, swapAB: settings.swapABButtons)
        }
        inputView?.window?.makeFirstResponder(inputView)
    }

    /// Keys currently held on the host. Released when input is paused so nothing stays stuck.
    private var pressedKeys = Set<UInt16>()

    private func releaseAllKeys() {
        guard let engine = engine else { pressedKeys.removeAll(); return }
        for vk in pressedKeys { engine.sendKey(vk: vk, down: false, modifiers: 0) }
        pressedKeys.removeAll()
    }

    private func teardownInput() {
        releaseAllKeys()
        gamepad = nil
        inputView?.endCapture()
    }

    // MARK: Live mode

    private func startLive() {
        guard let host = host else {
            phase = .failed(strings.t("stream.error.notPaired"))
            return
        }
        phase = .preparing
        stats.hostLabel = host.displayName
        startTask = Task { [weak self] in
            await self?.runLive(initialHost: host)
        }
    }

    private static func pseudoApp(uuid: String, name: String, appID: String) -> RemoteApp {
        var app = RemoteApp(id: "", appID: appID, name: name)
        app.uuid = uuid
        app.id = app.stableID
        return app
    }

    private func localizedFailure(_ failure: LaunchFailure) -> String {
        switch failure {
        case .terminated: return strings.t("stream.terminated")
        case .alreadyRunning: return strings.t("stream.error.alreadyRunning")
        case .busy: return strings.t("stream.error.busy")
        case .notPaired: return strings.t("stream.error.notPaired")
        case .message(let text): return text
        }
    }

    private func runLive(initialHost: Host) async {
        var host = initialHost
        if let probe = await ServerClient.probe(host: host, timeout: 4) {
            host.apply(serverInfo: probe.info, latencyMs: probe.latencyMs, overHTTPS: probe.usedHTTPS)
        }
        if Task.isCancelled || isStopped { return }
        phase = .connecting(stage: Int32(STAGE_NONE))

        guard host.pairState == .paired, host.hasStoredCert,
              CredentialStore.shared.clientCredential != nil,
              CredentialStore.shared.serverCertPEM(for: host.id) != nil else {
            phase = .failed(strings.t("stream.error.notPaired"))
            return
        }

        let app: RemoteApp
        if request.isRemoteInput {
            app = StreamSession.pseudoApp(uuid: ApolloProtocolIDs.remoteInputUUID, name: "Remote Input", appID: request.appID ?? "0")
        } else if request.isTerminate {
            app = StreamSession.pseudoApp(uuid: ApolloProtocolIDs.terminateUUID, name: "Terminate App", appID: request.appID ?? "0")
        } else if let appID = request.appID, let found = host.apps.first(where: { $0.id == appID }) {
            app = found
        } else {
            phase = .failed(strings.t("stream.error.appMissing"))
            return
        }

        let result = await ServerClient.launch(host: host, app: app, settings: settings)
        if Task.isCancelled || isStopped { return }
        switch result {
        case .failure(let failure):
            if request.isTerminate && failure == .terminated {
                phase = .ended(strings.t("stream.terminated"))
            } else {
                phase = .failed(localizedFailure(failure))
            }
        case .success(let launch):
            if request.isTerminate {
                phase = .ended(strings.t("stream.terminated"))
                return
            }
            guard !launch.sessionURL.isEmpty else {
                phase = .failed(strings.t("stream.error.noSessionURL"))
                return
            }
            startEngine(host: host, app: app, launch: launch)
        }
    }

    private func startEngine(host: Host, app: RemoteApp, launch: LaunchSuccess) {
        guard !isStopped else { return }
        let engine = StreamEngine(host: host, app: app, settings: settings, launch: launch)
        self.engine = engine
        if let layer = pendingLayer { engine.video.attach(layer: layer) }
        engine.onEvent = { [weak self] event in
            DispatchQueue.main.async { self?.handle(event) }
        }
        engine.start()
    }

    private func handle(_ event: EngineEvent) {
        switch event {
        case .stageStarting(let stage):
            if phase.isTerminal { return }
            phase = .connecting(stage: stage)
        case .stageComplete:
            break
        case .stageFailed(let stage, let code):
            let name = String(cString: LiGetStageName(stage))
            phase = .failed(strings.f("stream.error.stage", name, Int(code)))
        case .connected:
            phase = .streaming
            stats.connected = true
            installInputIfNeeded()
        case .terminated(let code):
            stats.connected = false
            teardownInput()
            if code == 0 {
                phase = .ended(strings.t("stream.terminated"))
            } else if code == Int32(ML_ERROR_GRACEFUL_TERMINATION) {
                phase = .ended(strings.t("stream.terminated"))
            } else if code == Int32(ML_ERROR_NO_VIDEO_TRAFFIC) {
                phase = .failed(strings.t("stream.error.noVideoTraffic"))
            } else {
                phase = .failed(strings.f("stream.error.terminated", Int(code)))
            }
        case .statusUpdate(let status):
            connectionQualityPoor = status == Int32(CONN_STATUS_POOR)
        case .hdrMode(let enabled):
            hdrActive = enabled
        case .firstFrame:
            videoReady = true
        case .startReturned(let rc):
            if rc != 0 {
                if !phase.isTerminal {
                    phase = .failed(strings.f("stream.error.start", Int(rc)))
                }
            } else if case .connecting = phase {
                phase = .failed(strings.t("stream.error.closed"))
            }
        }
    }

    // MARK: Demo mode

    private func startDemo() {
        phase = .connecting(stage: 4)
        demoStart = Date()
        demoTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard let self = self, !Task.isCancelled, !self.isStopped else { return }
            if case .connecting = self.phase { self.phase = .connecting(stage: 6) }
            try? await Task.sleep(nanoseconds: 550_000_000)
            guard !Task.isCancelled, !self.isStopped else { return }
            if case .connecting = self.phase { self.phase = .connecting(stage: 10) }
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled, !self.isStopped else { return }
            if case .connecting = self.phase {
                self.phase = .streaming
                self.videoReady = true
            }
        }
    }

    /// Snapshot/QA helper: forces a phase so overlays can be rendered offscreen.
    func previewPhase(_ phase: StreamPhase) {
        self.phase = phase
    }

    /// Used by snapshots and the self-test: jumps straight to a live-looking demo frame.
    func forceDemoStreaming() {
        guard demoMode else { return }
        demoTask?.cancel()
        demoStart = Date().addingTimeInterval(-4.2)
        phase = .streaming
        videoReady = true
        if timer == nil { startTimer() }
        tick()
    }

    // MARK: Stats timer

    private func startTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let now = Date()
        let dt = max(0.05, min(2.0, now.timeIntervalSince(lastTick)))
        lastTick = now
        if demoMode { tickDemo(elapsed: now.timeIntervalSince(demoStart), dt: dt) } else { tickLive(dt: dt) }
    }

    private func tickLive(dt: TimeInterval) {
        guard let engine = engine else { return }
        let snap = engine.video.statsSnapshot()
        let dframes = snap.frames >= lastFrames ? snap.frames - lastFrames : snap.frames
        lastFrames = snap.frames
        let instFPS = Double(dframes) / dt
        if lastFpsSmooth == 0 {
            lastFpsSmooth = instFPS
        } else {
            lastFpsSmooth = lastFpsSmooth * 0.55 + instFPS * 0.45
        }

        let rtp = engine.rtpStats()
        var measuredMbps = 0.0
        var loss = stats.lossPercent
        if let prev = lastRTPSample {
            let bytesDelta = rtp.byteCountReceived &- prev.byteCountReceived
            measuredMbps = Double(bytesDelta) * 8.0 / dt / 1_000_000.0
            let videoDelta = rtp.packetCountVideo &- prev.packetCountVideo
            let fecDelta = rtp.packetCountFec &- prev.packetCountFec
            let fecRecoveredDelta = rtp.packetCountFecRecovered &- prev.packetCountFecRecovered
            let failedDelta = rtp.packetCountFecFailed &- prev.packetCountFecFailed
            let delivered = UInt64(videoDelta) + UInt64(fecDelta) + UInt64(fecRecoveredDelta)
            let lost = UInt64(failedDelta)
            let total = delivered + lost
            loss = total > 0 ? min(100, 100.0 * Double(lost) / Double(total)) : 0.0
        }
        lastRTPSample = rtp
        lastBytes = rtp.byteCountReceived
        lastPackets = rtp.packetCountVideo
        lastFecFailed = rtp.packetCountFecFailed

        var updated = stats
        updated.fps = lastFpsSmooth
        updated.bitrateMbps = measuredMbps
        updated.lossPercent = loss
        updated.frames = snap.frames
        updated.codec = snap.codec
        if snap.width > 0 { updated.width = Int(snap.width) }
        if snap.height > 0 { updated.height = Int(snap.height) }
        updated.rttMs = engine.rttInfo()?.ms
        updated.pending = engine.pendingVideoFrames()
        updated.connected = true
        if updated != stats { stats = updated }
        _ = lastBytes; _ = lastPackets; _ = lastFecFailed
    }

    private func tickDemo(elapsed: TimeInterval, dt: TimeInterval) {
        let targetFPS = Double(settings.fps)
        let wobble = 0.35 * sin(elapsed * 1.7) + 0.15 * sin(elapsed * 3.1)
        let fps = targetFPS + wobble
        let targetMbps = Double(settings.bitrateKbps) / 1000.0
        let bitrate = targetMbps * (0.985 + 0.028 * sin(elapsed * 0.9 + 0.6))
        let baseRTT = host?.latencyMs ?? 6
        let rtt = max(1, baseRTT + Int((1.6 * sin(elapsed * 1.1)).rounded()))
        let loss = max(0, 0.06 + 0.05 * sin(elapsed * 0.7))
        let pending = max(0, Int((1.2 + 1.1 * sin(elapsed * 2.3)).rounded()))
        let frames = UInt64(max(0, elapsed) * targetFPS)
        var updated = stats
        updated.isDemo = true
        updated.fps = fps
        updated.bitrateMbps = bitrate
        updated.rttMs = rtt
        updated.lossPercent = loss
        updated.frames = frames
        updated.pending = pending
        updated.codec = "H.264"
        updated.width = Int(settings.resolution.width)
        updated.height = Int(settings.resolution.height)
        updated.connected = (phase == .streaming)
        if updated != stats { stats = updated }
    }

    // MARK: Server commands (live only)

    @discardableResult
    func sendServerCommand(_ index: Int) -> Bool {
        guard let engine = engine, phase == .streaming else { return false }
        return engine.sendExecServerCommand(index: index) == 0
    }

    var canSendServerCommands: Bool {
        !demoMode && engine != nil && phase == .streaming
    }

    // MARK: Input handlers (called from StreamInputView)

    func handleKeyEvent(_ event: NSEvent, down: Bool) -> Bool {
        if event.keyCode == 53 { // Escape: pause menu
            if down { toggleOverlay() }
            return true
        }
        guard phase == .streaming, !showOverlay, settings.captureKeyboard, let engine = engine else { return false }
        if let vk = KeyMap.vk(for: event.keyCode) {
            if down { pressedKeys.insert(vk) } else { pressedKeys.remove(vk) }
            engine.sendKey(vk: vk, down: down, modifiers: KeyMap.modifiers(event.modifierFlags))
            return true
        }
        return false
    }

    func handleFlagsChanged(_ event: NSEvent) -> Bool {
        guard phase == .streaming, !showOverlay, settings.captureKeyboard, let engine = engine else { return false }
        if let mod = KeyMap.modifier(keyCode: event.keyCode, flags: event.modifierFlags) {
            if mod.down { pressedKeys.insert(mod.vk) } else { pressedKeys.remove(mod.vk) }
            engine.sendKey(vk: mod.vk, down: mod.down, modifiers: KeyMap.modifiers(event.modifierFlags))
            return true
        }
        return false
    }

    func handleMouseMove(deltaX: CGFloat, deltaY: CGFloat) {
        guard phase == .streaming, !showOverlay, settings.captureMouse, let engine = engine else { return }
        let sensitivity = settings.mouseSensitivity
        let dx = Int16(clamping: Int((deltaX * sensitivity).rounded()))
        let dy = Int16(clamping: Int((deltaY * sensitivity).rounded()))
        if dx != 0 || dy != 0 { engine.sendMouseMove(dx: dx, dy: dy) }
    }

    func handleMouseButton(_ button: Int32, down: Bool) {
        guard phase == .streaming, !showOverlay, settings.captureMouse, let engine = engine else { return }
        engine.sendMouseButton(button: button, down: down)
    }

    func handleScroll(deltaY: CGFloat, precise: Bool) {
        guard phase == .streaming, !showOverlay, settings.captureMouse, let engine = engine else { return }
        let value = settings.invertScroll ? -deltaY : deltaY
        if precise {
            let amount = Int16(clamping: Int(value.rounded()))
            if amount != 0 { engine.sendHighResScroll(amount) }
        } else {
            // Line-based wheels report fractional deltas for slow notches; send them as
            // high-resolution units (120 per notch) instead of rounding them away.
            let amount = Int16(clamping: Int((value * 120).rounded()))
            if amount != 0 { engine.sendHighResScroll(amount) }
        }
    }
}
