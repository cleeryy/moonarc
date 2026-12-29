//
//  AudioPlayer.swift
//  MoonArc for macOS
//
//  Decodes the Opus multistream audio from moonlight-common-c with libopus and
//  plays it through an AudioToolbox AudioQueue (16-bit interleaved PCM).
//

import Foundation
import AudioToolbox

private func moonArcAudioQueueCallback(_ userData: UnsafeMutableRawPointer?, _ queue: AudioQueueRef, _ buffer: AudioQueueBufferRef) {
    guard let userData = userData else { return }
    let player = Unmanaged<AudioPlayer>.fromOpaque(userData).takeUnretainedValue()
    player.recycle(buffer)
}

final class AudioPlayer {
    private var queue: AudioQueueRef?
    private var decoder: OpaquePointer?
    private var sampleRate: Int32 = 48000
    private var channelCount: Int = 2
    private var samplesPerFrame: Int32 = 240
    private let lock = NSLock()
    private var freeBuffers: [AudioQueueBufferRef] = []
    private var allBuffers: [AudioQueueBufferRef] = []
    private(set) var isRunning = false
    private(set) var decodedSamples: UInt64 = 0

    init?(config: OPUS_MULTISTREAM_CONFIGURATION) {
        var cfg = config
        sampleRate = cfg.sampleRate
        channelCount = Int(cfg.channelCount)
        samplesPerFrame = cfg.samplesPerFrame
        guard sampleRate > 0, channelCount > 0, channelCount <= 8, samplesPerFrame > 0 else { return nil }

        var error: Int32 = 0
        let decoderPtr: OpaquePointer? = withUnsafeBytes(of: &cfg.mapping) { raw -> OpaquePointer? in
            guard let mapping = raw.bindMemory(to: UInt8.self).baseAddress else { return nil }
            return opus_multistream_decoder_create(cfg.sampleRate, cfg.channelCount, cfg.streams, cfg.coupledStreams, mapping, &error)
        }
        guard error == OPUS_OK, let created = decoderPtr else { return nil }
        decoder = created

        var asbd = AudioStreamBasicDescription()
        asbd.mSampleRate = Float64(sampleRate)
        asbd.mFormatID = kAudioFormatLinearPCM
        asbd.mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked
        asbd.mBytesPerPacket = UInt32(2 * channelCount)
        asbd.mFramesPerPacket = 1
        asbd.mBytesPerFrame = UInt32(2 * channelCount)
        asbd.mChannelsPerFrame = UInt32(channelCount)
        asbd.mBitsPerChannel = 16

        var newQueue: AudioQueueRef?
        let status = AudioQueueNewOutput(&asbd, moonArcAudioQueueCallback, Unmanaged.passUnretained(self).toOpaque(), nil, nil, 0, &newQueue)
        guard status == noErr, let audioQueue = newQueue else {
            opus_multistream_decoder_destroy(created)
            decoder = nil
            return nil
        }
        queue = audioQueue

        let framesPerBuffer = max(samplesPerFrame * 4, 480)
        let bufferBytes = Int(framesPerBuffer) * 2 * channelCount
        for _ in 0..<8 {
            var buffer: AudioQueueBufferRef?
            if AudioQueueAllocateBuffer(audioQueue, UInt32(bufferBytes), &buffer) == noErr, let buf = buffer {
                buf.pointee.mAudioDataByteSize = 0
                allBuffers.append(buf)
                freeBuffers.append(buf)
            }
        }
        guard !freeBuffers.isEmpty else {
            cleanup()
            return nil
        }
    }

    func start() {
        guard let queue = queue, !isRunning else { return }
        let status = AudioQueueStart(queue, nil)
        if status == noErr { isRunning = true }
    }

    func recycle(_ buffer: AudioQueueBufferRef) {
        lock.lock()
        freeBuffers.append(buffer)
        lock.unlock()
    }

    /// Called on the moonlight-common-c audio thread.
    func decodeAndPlay(sampleData: UnsafeMutablePointer<CChar>?, sampleLength: Int32) {
        guard let queue = queue, let decoder = decoder, isRunning, let data = sampleData, sampleLength > 0 else { return }
        // Backpressure: skip this packet if Moonlight already buffers more than ~30 ms.
        if LiGetPendingAudioDuration() > 30 { return }

        lock.lock()
        guard let buffer = freeBuffers.popLast() else {
            lock.unlock()
            return
        }
        let bytesPerFrame = 2 * channelCount
        let maxFrames = Int(buffer.pointee.mAudioDataBytesCapacity) / bytesPerFrame
        guard maxFrames > 0 else {
            freeBuffers.append(buffer)
            lock.unlock()
            return
        }
        let pcm = buffer.pointee.mAudioData.assumingMemoryBound(to: Int16.self)
        let decoded = opus_multistream_decode(decoder, data, sampleLength, pcm, Int32(maxFrames), 0)
        if decoded > 0 {
            buffer.pointee.mAudioDataByteSize = UInt32(Int(decoded) * bytesPerFrame)
            decodedSamples += UInt64(decoded)
            lock.unlock()
            if AudioQueueEnqueueBuffer(queue, buffer, 0, nil) != noErr {
                recycle(buffer)
            }
        } else {
            freeBuffers.append(buffer)
            lock.unlock()
        }
    }

    func stop() {
        guard let queue = queue, isRunning else { return }
        AudioQueuePause(queue)
        isRunning = false
    }

    func cleanup() {
        if let queue = queue {
            AudioQueueStop(queue, true)
            AudioQueueDispose(queue, true)
            self.queue = nil
        }
        if let decoder = decoder {
            opus_multistream_decoder_destroy(decoder)
            self.decoder = nil
        }
        lock.lock()
        allBuffers.removeAll()
        freeBuffers.removeAll()
        lock.unlock()
        isRunning = false
    }

    deinit {
        cleanup()
    }
}
