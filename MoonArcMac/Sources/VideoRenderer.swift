//
//  VideoRenderer.swift
//  MoonArc for macOS
//
//  Decodes the Moonlight video stream (H.264 / HEVC, Annex B) into an
//  AVSampleBufferDisplayLayer — the same low-latency approach as the MoonArc
//  iOS client. Parameter sets (SPS/PPS/VPS) are captured from IDR decode units
//  to build the CMVideoFormatDescription; picture data is converted from
//  Annex B start codes to length-prefixed NAL units.
//

import Foundation
import AVFoundation
import VideoToolbox
import CoreMedia
import CoreVideo

final class VideoRenderer {
    private let lock = NSLock()
    private weak var layer: AVSampleBufferDisplayLayer?
    private var formatDesc: CMVideoFormatDescription?
    private var parameterSets: [Data] = []
    private var videoFormat: Int32 = 0
    private(set) var width: Int32 = 0
    private(set) var height: Int32 = 0
    private(set) var frameRate: Int32 = 0
    private var framesSubmitted: UInt64 = 0
    private var keyFrames: UInt64 = 0
    private(set) var hdrEnabled: Bool = false
    private var firstFrameNotified = false

    var onFirstFrame: (() -> Void)?

    private let h264Mask: Int32 = 0x0F
    private let hevcMask: Int32 = 0x0F00

    /// Thread-safe snapshot for the stats HUD.
    func statsSnapshot() -> (frames: UInt64, codec: String, width: Int32, height: Int32) {
        lock.lock()
        let frames = framesSubmitted
        let w = width
        let h = height
        lock.unlock()
        return (frames, codecName, w, h)
    }

    var codecName: String {
        lock.lock()
        let format = videoFormat
        lock.unlock()
        switch format {
        case 0x00000001: return "H.264"
        case 0x00000100: return "HEVC"
        case 0x00000200: return hdrEnabled ? "HEVC Main 10 HDR" : "HEVC Main 10"
        default: return format == 0 ? "—" : "Codec 0x\(String(format: "%X", format))"
        }
    }

    func attach(layer: AVSampleBufferDisplayLayer) {
        lock.lock()
        self.layer = layer
        layer.isHidden = (framesSubmitted == 0)
        let failed = layer.status == .failed
        lock.unlock()
        if failed { layer.flush() }
    }

    func setup(videoFormat: Int32, width: Int32, height: Int32, redrawRate: Int32) -> Int32 {
        lock.lock()
        self.videoFormat = videoFormat
        self.width = width
        self.height = height
        self.frameRate = redrawRate
        parameterSets.removeAll()
        formatDesc = nil
        framesSubmitted = 0
        keyFrames = 0
        firstFrameNotified = false
        let currentLayer = layer
        lock.unlock()
        if let currentLayer = currentLayer {
            currentLayer.isHidden = true
            currentLayer.flush()
        }
        return 0
    }

    func start() {}

    func stop() {
        lock.lock()
        let currentLayer = layer
        lock.unlock()
        currentLayer?.flush()
    }

    func cleanup() {
        lock.lock()
        formatDesc = nil
        parameterSets.removeAll()
        lock.unlock()
    }

    func setHdrMode(_ enabled: Bool) {
        lock.lock()
        hdrEnabled = enabled
        lock.unlock()
    }

    /// Called on moonlight-common-c's decoder thread for every decode unit.
    func submit(decodeUnit: PDECODE_UNIT?) -> Int32 {
        guard let du = decodeUnit else { return DR_OK }
        let frameType = du.pointee.frameType
        let isIDR = frameType == FRAME_TYPE_IDR

        // 1) Collect parameter sets and picture data.
        var newParamSets: [Data] = []
        var picData = Data()
        var entry = du.pointee.bufferList
        while let current = entry {
            let bufferType = current.pointee.bufferType
            let length = Int(current.pointee.length)
            if let dataPtr = current.pointee.data, length > 0 {
                if bufferType == BUFFER_TYPE_SPS || bufferType == BUFFER_TYPE_PPS || bufferType == BUFFER_TYPE_VPS {
                    if isIDR {
                        let bytes = [UInt8](UnsafeRawBufferPointer(start: dataPtr, count: length))
                        let startLen = (bytes.count > 3 && bytes[2] == 0x01) ? 3 : 4
                        if bytes.count > startLen {
                            newParamSets.append(Data(bytes[startLen...]))
                        }
                    }
                } else if bufferType == BUFFER_TYPE_PICDATA {
                    picData.append(contentsOf: UnsafeRawBufferPointer(start: dataPtr, count: length))
                }
                // BUFFER_TYPE_LOST / RECORD_START are ignored.
            }
            entry = current.pointee.next
        }

        lock.lock()
        let format = videoFormat
        if isIDR, !newParamSets.isEmpty {
            parameterSets.append(contentsOf: newParamSets)
        }
        let sets = parameterSets
        lock.unlock()

        if picData.isEmpty { return DR_OK }

        // 2) Build the format description on IDR frames once parameter sets are available.
        var desc = formatDescLocked()
        if isIDR && !newParamSets.isEmpty {
            desc = buildFormatDescription(format: format, sets: sets)
            lock.lock()
            formatDesc = desc
            let needed = (format & hevcMask) != 0 ? 3 : 2
            if parameterSets.count > needed { parameterSets.removeFirst(parameterSets.count - needed) }
            lock.unlock()
        }
        guard let description = desc else { return DR_NEED_IDR }

        // 3) Annex B → AVCC (4-byte NAL length prefixes).
        guard let avcc = VideoRenderer.avcc(from: picData) else { return DR_OK }

        // 4) Wrap in a CMSampleBuffer.
        var blockBuffer: CMBlockBuffer?
        let createStatus = CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault,
                                                              memoryBlock: nil,
                                                              blockLength: avcc.count,
                                                              blockAllocator: kCFAllocatorDefault,
                                                              customBlockSource: nil,
                                                              offsetToData: 0,
                                                              dataLength: avcc.count,
                                                              flags: 0,
                                                              blockBufferOut: &blockBuffer)
        guard createStatus == kCMBlockBufferNoErr, let bb = blockBuffer else { return DR_NEED_IDR }
        let copyStatus = avcc.withUnsafeBytes { raw -> OSStatus in
            guard let base = raw.baseAddress else { return -1 }
            return CMBlockBufferReplaceDataBytes(with: base, blockBuffer: bb, offsetIntoDestination: 0, dataLength: avcc.count)
        }
        guard copyStatus == kCMBlockBufferNoErr else { return DR_NEED_IDR }

        var timing = CMSampleTimingInfo(duration: .invalid,
                                        presentationTimeStamp: CMTime(value: Int64(du.pointee.presentationTimeUs), timescale: 1_000_000),
                                        decodeTimeStamp: .invalid)
        var sampleBuffer: CMSampleBuffer?
        let sampleStatus = CMSampleBufferCreateReady(allocator: kCFAllocatorDefault,
                                                     dataBuffer: bb,
                                                     formatDescription: description,
                                                     sampleCount: 1,
                                                     sampleTimingEntryCount: 1,
                                                     sampleTimingArray: &timing,
                                                     sampleSizeEntryCount: 0,
                                                     sampleSizeArray: nil,
                                                     sampleBufferOut: &sampleBuffer)
        guard sampleStatus == noErr, let sample = sampleBuffer else { return DR_NEED_IDR }

        lock.lock()
        framesSubmitted += 1
        if isIDR { keyFrames += 1 }
        let currentLayer = layer
        let shouldNotifyFirstFrame = !firstFrameNotified
        if shouldNotifyFirstFrame && currentLayer != nil { firstFrameNotified = true }
        lock.unlock()

        guard let displayLayer = currentLayer else { return DR_OK }
        if displayLayer.status == .failed {
            displayLayer.flush()
            return DR_NEED_IDR
        }
        if isIDR { displayLayer.isHidden = false }
        displayLayer.enqueue(sample)
        if shouldNotifyFirstFrame {
            DispatchQueue.main.async { [weak self] in self?.onFirstFrame?() }
        }
        return DR_OK
    }

    private func formatDescLocked() -> CMVideoFormatDescription? {
        lock.lock()
        defer { lock.unlock() }
        return formatDesc
    }

    private func buildFormatDescription(format: Int32, sets: [Data]) -> CMVideoFormatDescription? {
        guard !sets.isEmpty else { return nil }
        var pointers: [UnsafePointer<UInt8>] = []
        var sizes: [Int] = []
        var storage: [UnsafeMutablePointer<UInt8>] = []
        defer { storage.forEach { $0.deallocate() } }
        for set in sets {
            let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: max(1, set.count))
            set.copyBytes(to: buffer, count: set.count)
            storage.append(buffer)
            pointers.append(UnsafePointer(buffer))
            sizes.append(set.count)
        }
        var out: CMVideoFormatDescription?
        if (format & hevcMask) != 0 {
            guard pointers.count >= 3 else { return nil }
            let status = CMVideoFormatDescriptionCreateFromHEVCParameterSets(allocator: kCFAllocatorDefault,
                                                                             parameterSetCount: 3,
                                                                             parameterSetPointers: pointers,
                                                                             parameterSetSizes: sizes,
                                                                             nalUnitHeaderLength: 4,
                                                                             extensions: nil,
                                                                             formatDescriptionOut: &out)
            return status == noErr ? out : nil
        } else {
            guard pointers.count >= 2 else { return nil }
            let status = CMVideoFormatDescriptionCreateFromH264ParameterSets(allocator: kCFAllocatorDefault,
                                                                             parameterSetCount: 2,
                                                                             parameterSetPointers: pointers,
                                                                             parameterSetSizes: sizes,
                                                                             nalUnitHeaderLength: 4,
                                                                             formatDescriptionOut: &out)
            return status == noErr ? out : nil
        }
    }

    /// Converts an Annex B byte stream (00 00 01 / 00 00 00 01 start codes) to AVCC.
    static func avcc(from data: Data) -> [UInt8]? {
        let bytes = [UInt8](data)
        guard bytes.count > 4 else { return nil }
        var starts: [Int] = []   // index of the 00 00 01 pattern
        var i = 0
        while i + 2 < bytes.count {
            if bytes[i] == 0 && bytes[i + 1] == 0 && bytes[i + 2] == 1 {
                starts.append(i)
                i += 3
            } else {
                i += 1
            }
        }
        guard !starts.isEmpty else { return nil }
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count + starts.count * 4)
        for (idx, patternStart) in starts.enumerated() {
            let nalStart = patternStart + 3
            let nalEnd = idx + 1 < starts.count ? starts[idx + 1] : bytes.count
            guard nalEnd > nalStart else { continue }
            // If the next start code was 4 bytes, its leading zero sits at nalEnd - 1; keep it
            // (decoders accept trailing_zero_8bits).
            let length = nalEnd - nalStart
            out.append(UInt8((length >> 24) & 0xFF))
            out.append(UInt8((length >> 16) & 0xFF))
            out.append(UInt8((length >> 8) & 0xFF))
            out.append(UInt8(length & 0xFF))
            out.append(contentsOf: bytes[nalStart..<nalEnd])
        }
        return out.isEmpty ? nil : out
    }
}
