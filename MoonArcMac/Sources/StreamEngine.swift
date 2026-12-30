//
//  StreamEngine.swift
//  MoonArc for macOS
//
//  Owns a single moonlight-common-c connection: LiStartConnection with the
//  stream configuration built from AppSettings, callbacks forwarded from the
//  C shim into VideoRenderer / AudioPlayer, plus input and stats helpers.
//

import Foundation
import AVFoundation

enum EngineEvent {
    case stageStarting(Int32)
    case stageComplete(Int32)
    case stageFailed(stage: Int32, errorCode: Int32)
    case connected
    case terminated(Int32)
    case statusUpdate(Int32)
    case hdrMode(Bool)
    case firstFrame
    case startReturned(Int32)
}

final class StreamEngine {
    let host: Host
    let app: RemoteApp
    let settings: AppSettings
    let launch: LaunchSuccess
    let video = VideoRenderer()

    var audio: AudioPlayer?
    private let engineQueue = DispatchQueue(label: "org.moonarc.stream-engine", qos: .userInitiated)
    private var retainedStrings: [UnsafeMutablePointer<CChar>] = []
    private var stopping = false

    /// moonlight-common-c keeps process-wide state, so only one start/stop may run at a time.
    private static let connectionLock = NSLock()
    /// Engine whose connection is currently established. Guarded by `connectionLock`; the strong
    /// reference keeps the engine alive while the C shim holds it unretained.
    private static var connectionOwner: StreamEngine?

    /// Events are emitted from moonlight-common-c threads; observers hop to the main queue.
    var onEvent: ((EngineEvent) -> Void)?

    init(host: Host, app: RemoteApp, settings: AppSettings, launch: LaunchSuccess) {
        self.host = host
        self.app = app
        self.settings = settings
        self.launch = launch
        video.onFirstFrame = { [weak self] in
            self?.onEvent?(.firstFrame)
        }
    }

    var audioPlayer: AudioPlayer? { audio }

    deinit {
        retainedStrings.forEach { free(UnsafeMutableRawPointer($0)) }
        retainedStrings.removeAll()
    }

    // MARK: Lifecycle

    func start() {
        engineQueue.async { [weak self] in
            self?.runBlocking()
        }
    }

    /// Called from any thread. Interrupts a pending start and stops an established session.
    func stop() {
        stopping = true
        LiInterruptConnection()
        // Strong capture on purpose: the engine must outlive LiStopConnection.
        DispatchQueue.global(qos: .userInitiated).async {
            StreamEngine.connectionLock.lock()
            if StreamEngine.connectionOwner === self {
                LiStopConnection()
                moonarc_set_active_engine(nil)
                StreamEngine.connectionOwner = nil
            }
            StreamEngine.connectionLock.unlock()
        }
    }

    private func cString(_ value: String?) -> UnsafeMutablePointer<CChar>? {
        guard let value = value, !value.isEmpty else { return nil }
        guard let dup = strdup(value) else { return nil }
        retainedStrings.append(dup)
        return dup
    }

    private func runBlocking() {
        guard !stopping else {
            onEvent?(.startReturned(Int32(LI_PS_FAILED)))
            return
        }
        retainedStrings.forEach { free(UnsafeMutableRawPointer($0)) }
        retainedStrings.removeAll()

        let addr = cString(host.address)
        let appVersion = cString(host.serverAppVersion ?? "") ?? cString("0")
        let gfeVersion = cString(host.gfeVersion)
        let sessionURL = cString(launch.sessionURL)

        var serverInfo = SERVER_INFORMATION()
        LiInitializeServerInformation(&serverInfo)
        serverInfo.address = UnsafePointer(addr)
        serverInfo.serverInfoAppVersion = UnsafePointer(appVersion)
        serverInfo.serverInfoGfeVersion = UnsafePointer(gfeVersion)
        serverInfo.rtspSessionUrl = UnsafePointer(sessionURL)
        serverInfo.serverCodecModeSupport = Int32(host.serverCodecModeSupport)

        var config = STREAM_CONFIGURATION()
        LiInitializeStreamConfiguration(&config)
        let size = settings.resolution
        config.width = Int32(size.width)
        config.height = Int32(size.height)
        config.fps = Int32(settings.fps)
        config.bitrate = Int32(settings.bitrateKbps)
        config.packetSize = 1392
        config.streamingRemotely = Int32(STREAM_CFG_AUTO)
        config.audioConfiguration = Int32(settings.audioMode.audioConfiguration)
        config.supportedVideoFormats = effectiveVideoFormats()
        config.clientRefreshRateX100 = Int32(settings.clientRefreshRateX100)
        config.colorSpace = 1 // COLORSPACE_REC_709
        config.colorRange = 0 // COLOR_RANGE_LIMITED
        config.encryptionFlags = -1 // ENCFLG_ALL
        launch.riKey.withUnsafeBytes { raw in
            withUnsafeMutableBytes(of: &config.remoteInputAesKey) { dest in
                dest.copyMemory(from: UnsafeRawBufferPointer(rebasing: raw.prefix(16)))
            }
        }
        var beID = UInt32(bitPattern: launch.riKeyID).bigEndian
        withUnsafeBytes(of: &beID) { raw in
            withUnsafeMutableBytes(of: &config.remoteInputAesIv) { dest in
                dest.copyMemory(from: UnsafeRawBufferPointer(rebasing: raw.prefix(4)))
            }
        }

        var cl = CONNECTION_LISTENER_CALLBACKS()
        var dr = DECODER_RENDERER_CALLBACKS()
        var ar = AUDIO_RENDERER_CALLBACKS()
        moonarc_install_callbacks(&cl, &dr, &ar)

        StreamEngine.connectionLock.lock()
        if StreamEngine.connectionOwner != nil {
            // A previous session was not torn down yet (fast retry): stop it before starting.
            LiStopConnection()
            StreamEngine.connectionOwner = nil
        }
        moonarc_set_active_engine(Unmanaged.passUnretained(self).toOpaque())
        // LiStartConnection returns once the connection is established (0) or has failed; the
        // session then keeps running on moonlight-common-c threads until stop() is called.
        let rc = LiStartConnection(&serverInfo, &config, &cl, &dr, &ar, nil, 0, nil, 0)
        if rc == 0 {
            StreamEngine.connectionOwner = self
        } else {
            moonarc_set_active_engine(nil)
        }
        StreamEngine.connectionLock.unlock()
        onEvent?(.startReturned(rc))
    }

    private func effectiveVideoFormats() -> Int32 {
        let h264: Int32 = 0x00000001
        let hevc: Int32 = 0x00000100
        let hevc10: Int32 = 0x00000200
        var offered = Int32(settings.supportedVideoFormats) & (h264 | hevc | hevc10)
        let hostMask = Int32(host.serverCodecModeSupport)
        let hostOffered: Int32 = hostMask != 0 ? (hostMask & (h264 | hevc | hevc10)) : (h264 | hevc)
        var result = offered & hostOffered
        if result == 0 {
            offered = offered == 0 ? h264 : offered
            result = offered & hostOffered
        }
        if result == 0 { result = hostOffered == 0 ? h264 : (hostOffered & h264 != 0 ? h264 : hostOffered) }
        // HDR requires HEVC Main10.
        if !settings.hdr { result &= ~hevc10 }
        return result != 0 ? result : h264
    }

    // MARK: Stats

    func rttInfo() -> (ms: Int, varianceMs: Int)? {
        var rtt: UInt32 = 0
        var variance: UInt32 = 0
        if LiGetEstimatedRttInfo(&rtt, &variance), rtt > 0 {
            return (Int(rtt), Int(variance))
        }
        return nil
    }

    func rtpStats() -> RTP_VIDEO_STATS {
        var stats = RTP_VIDEO_STATS()
        LiGetRTPVideoStats(&stats)
        return stats
    }

    func pendingVideoFrames() -> Int {
        Int(LiGetPendingVideoFrames())
    }

    // MARK: Input

    func sendKey(vk: UInt16, down: Bool, modifiers: Int32) {
        _ = LiSendKeyboardEvent(Int16(vk), Int8(down ? KEY_ACTION_DOWN : KEY_ACTION_UP), Int8(truncatingIfNeeded: modifiers))
    }

    func sendMouseMove(dx: Int16, dy: Int16) {
        _ = LiSendMouseMoveEvent(dx, dy)
    }

    func sendMouseButton(button: Int32, down: Bool) {
        _ = LiSendMouseButtonEvent(Int8(down ? BUTTON_ACTION_PRESS : BUTTON_ACTION_RELEASE), button)
    }

    func sendScroll(clicks: Int) {
        let clamped = Int8(clamping: max(-127, min(127, clicks)))
        _ = LiSendScrollEvent(clamped)
    }

    func sendHighResScroll(_ amount: Int16) {
        _ = LiSendHighResScrollEvent(amount)
    }

    func sendController(index: Int, mask: UInt16, buttons: Int32, lt: UInt8, rt: UInt8, lx: Int16, ly: Int16, rx: Int16, ry: Int16) {
        _ = LiSendMultiControllerEvent(UInt8(clamping: index), mask, buttons, lt, rt, lx, ly, rx, ry)
    }

    func sendExecServerCommand(index: Int) -> Int32 {
        LiSendExecServerCmd(UInt8(clamping: index))
    }
}

// MARK: - C callback trampolines (see MoonArcStreamShim.c)

@_cdecl("moonarc_engine_stage_starting")
public func moonarcEngineStageStarting(_ engine: UnsafeMutableRawPointer?, _ stage: Int32) {
    guard let engine = engine else { return }
    Unmanaged<StreamEngine>.fromOpaque(engine).takeUnretainedValue().onEvent?(.stageStarting(stage))
}

@_cdecl("moonarc_engine_stage_complete")
public func moonarcEngineStageComplete(_ engine: UnsafeMutableRawPointer?, _ stage: Int32) {
    guard let engine = engine else { return }
    Unmanaged<StreamEngine>.fromOpaque(engine).takeUnretainedValue().onEvent?(.stageComplete(stage))
}

@_cdecl("moonarc_engine_stage_failed")
public func moonarcEngineStageFailed(_ engine: UnsafeMutableRawPointer?, _ stage: Int32, _ errorCode: Int32) {
    guard let engine = engine else { return }
    Unmanaged<StreamEngine>.fromOpaque(engine).takeUnretainedValue().onEvent?(.stageFailed(stage: stage, errorCode: errorCode))
}

@_cdecl("moonarc_engine_connected")
public func moonarcEngineConnected(_ engine: UnsafeMutableRawPointer?) {
    guard let engine = engine else { return }
    Unmanaged<StreamEngine>.fromOpaque(engine).takeUnretainedValue().onEvent?(.connected)
}

@_cdecl("moonarc_engine_terminated")
public func moonarcEngineTerminated(_ engine: UnsafeMutableRawPointer?, _ errorCode: Int32) {
    guard let engine = engine else { return }
    Unmanaged<StreamEngine>.fromOpaque(engine).takeUnretainedValue().onEvent?(.terminated(errorCode))
}

@_cdecl("moonarc_engine_status")
public func moonarcEngineStatus(_ engine: UnsafeMutableRawPointer?, _ status: Int32) {
    guard let engine = engine else { return }
    Unmanaged<StreamEngine>.fromOpaque(engine).takeUnretainedValue().onEvent?(.statusUpdate(status))
}

@_cdecl("moonarc_engine_hdr")
public func moonarcEngineHDR(_ engine: UnsafeMutableRawPointer?, _ enabled: Int32) {
    guard let engine = engine else { return }
    let e = Unmanaged<StreamEngine>.fromOpaque(engine).takeUnretainedValue()
    e.video.setHdrMode(enabled != 0)
    e.onEvent?(.hdrMode(enabled != 0))
}

@_cdecl("moonarc_engine_video_setup")
public func moonarcEngineVideoSetup(_ engine: UnsafeMutableRawPointer?, _ videoFormat: Int32, _ width: Int32, _ height: Int32, _ redrawRate: Int32, _ drFlags: Int32) -> Int32 {
    guard let engine = engine else { return -1 }
    return Unmanaged<StreamEngine>.fromOpaque(engine).takeUnretainedValue().video.setup(videoFormat: videoFormat, width: width, height: height, redrawRate: redrawRate)
}

@_cdecl("moonarc_engine_video_start")
public func moonarcEngineVideoStart(_ engine: UnsafeMutableRawPointer?) {
    guard let engine = engine else { return }
    Unmanaged<StreamEngine>.fromOpaque(engine).takeUnretainedValue().video.start()
}

@_cdecl("moonarc_engine_video_stop")
public func moonarcEngineVideoStop(_ engine: UnsafeMutableRawPointer?) {
    guard let engine = engine else { return }
    Unmanaged<StreamEngine>.fromOpaque(engine).takeUnretainedValue().video.stop()
}

@_cdecl("moonarc_engine_video_cleanup")
public func moonarcEngineVideoCleanup(_ engine: UnsafeMutableRawPointer?) {
    guard let engine = engine else { return }
    Unmanaged<StreamEngine>.fromOpaque(engine).takeUnretainedValue().video.cleanup()
}

@_cdecl("moonarc_engine_video_submit")
public func moonarcEngineVideoSubmit(_ engine: UnsafeMutableRawPointer?, _ decodeUnit: PDECODE_UNIT?) -> Int32 {
    guard let engine = engine else { return DR_OK }
    return Unmanaged<StreamEngine>.fromOpaque(engine).takeUnretainedValue().video.submit(decodeUnit: decodeUnit)
}

@_cdecl("moonarc_engine_audio_init")
public func moonarcEngineAudioInit(_ engine: UnsafeMutableRawPointer?, _ audioConfiguration: Int32, _ opusConfig: UnsafePointer<OPUS_MULTISTREAM_CONFIGURATION>?, _ arFlags: Int32) -> Int32 {
    guard let engine = engine, let config = opusConfig else { return -1 }
    let e = Unmanaged<StreamEngine>.fromOpaque(engine).takeUnretainedValue()
    guard let player = AudioPlayer(config: config.pointee) else { return -1 }
    e.audio = player
    return 0
}

@_cdecl("moonarc_engine_audio_start")
public func moonarcEngineAudioStart(_ engine: UnsafeMutableRawPointer?) {
    guard let engine = engine else { return }
    Unmanaged<StreamEngine>.fromOpaque(engine).takeUnretainedValue().audio?.start()
}

@_cdecl("moonarc_engine_audio_stop")
public func moonarcEngineAudioStop(_ engine: UnsafeMutableRawPointer?) {
    guard let engine = engine else { return }
    Unmanaged<StreamEngine>.fromOpaque(engine).takeUnretainedValue().audio?.stop()
}

@_cdecl("moonarc_engine_audio_cleanup")
public func moonarcEngineAudioCleanup(_ engine: UnsafeMutableRawPointer?) {
    guard let engine = engine else { return }
    let e = Unmanaged<StreamEngine>.fromOpaque(engine).takeUnretainedValue()
    e.audio?.cleanup()
    e.audio = nil
}

@_cdecl("moonarc_engine_audio_sample")
public func moonarcEngineAudioSample(_ engine: UnsafeMutableRawPointer?, _ sampleData: UnsafeMutablePointer<CChar>?, _ sampleLength: Int32) {
    guard let engine = engine else { return }
    Unmanaged<StreamEngine>.fromOpaque(engine).takeUnretainedValue().audio?.decodeAndPlay(sampleData: sampleData, sampleLength: sampleLength)
}
