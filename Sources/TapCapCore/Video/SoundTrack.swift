//
//  SoundTrack.swift
//  TapCap
//
//  Created on 12/30/26.
//

import AVFoundation

/// A stereo track (AAC, 256 kbps, 48 kHz, as App Store Connect asks for), written in step with a video. It's silent, or has
/// a click track.
final class SoundTrack {
    static let sampleRate = 48_000
    static let channels = 2

    /// Samples in each piece written.
    static let pieceLength = 1024

    let input: AVAssetWriterInput

    /// How many samples have been written.
    private var written = 0
    private var isFinished = false
    private let clicks: ClickTrack?

    init(clicks: ClickTrack? = nil) {
        self.clicks = clicks
        self.input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVNumberOfChannelsKey: Self.channels,
            AVSampleRateKey: Self.sampleRate,
            AVEncoderBitRateKey: 256_000
        ])
        self.input.expectsMediaDataInRealTime = false
    }

    /// Writes sound up to `seconds` into the video.
    func append(until seconds: Double, writer: AVAssetWriter, url: URL) async throws {
        let end = Int(seconds * Double(Self.sampleRate))

        while self.written < end {
            try await writer.waitUntilReady(input: self.input, url: url)
            let count = min(Self.pieceLength, end - self.written)

            guard let piece = self.piece(samples: count, at: self.written), self.input.append(piece) else {
                throw VideoError.writeFailed(url, writer.error)
            }

            self.written += count
        }
    }

    /// Marks the sound finished once it's written up to `seconds`, the video's end.
    func finishIfWritten(until seconds: Double) {
        if self.isFinished || self.written < Int(seconds * Double(Self.sampleRate)) {
            return
        }

        self.input.markAsFinished()
        self.isFinished = true
    }

    /// Writes sound up to `seconds` for as long as the writer takes it, without waiting. Returns whether any
    /// was written.
    @discardableResult
    func appendWhileReady(until seconds: Double, writer: AVAssetWriter, url: URL) throws -> Bool {
        let end = Int(seconds * Double(Self.sampleRate))
        var wrote = false

        while self.written < end && self.input.isReadyForMoreMediaData {
            let count = min(Self.pieceLength, end - self.written)

            guard let piece = self.piece(samples: count, at: self.written), self.input.append(piece) else {
                throw VideoError.writeFailed(url, writer.error)
            }

            self.written += count
            wrote = true
        }

        return wrote
    }

    /// `samples` of 16-bit stereo sound, starting `start` samples in.
    private func piece(samples: Int, at start: Int) -> CMSampleBuffer? {
        var description = AudioStreamBasicDescription(
            mSampleRate: Float64(Self.sampleRate), mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
            mBytesPerPacket: UInt32(2 * Self.channels), mFramesPerPacket: 1, mBytesPerFrame: UInt32(2 * Self.channels),
            mChannelsPerFrame: UInt32(Self.channels), mBitsPerChannel: 16, mReserved: 0)
        var format: CMAudioFormatDescription?

        guard CMAudioFormatDescriptionCreate(allocator: nil, asbd: &description, layoutSize: 0, layout: nil, magicCookieSize: 0,
                                             magicCookie: nil, extensions: nil, formatDescriptionOut: &format) == noErr, let format else {
            return nil
        }

        let length = samples * 2 * Self.channels
        var block: CMBlockBuffer?

        guard CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: length, blockAllocator: nil,
                                                 customBlockSource: nil, offsetToData: 0, dataLength: length,
                                                 flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block) == noErr,
              let block, CMBlockBufferFillDataBytes(with: 0, blockBuffer: block, offsetIntoDestination: 0, dataLength: length) == noErr else {
            return nil
        }

        if let clicks = self.clicks {
            let levels = (start..<start + samples).flatMap { sample in
                let level = Int16(clicks.level(at: Double(sample) / Double(Self.sampleRate)) * Double(Int16.max))
                return Array(repeating: level, count: Self.channels)
            }

            guard CMBlockBufferReplaceDataBytes(with: levels, blockBuffer: block, offsetIntoDestination: 0, dataLength: length) == noErr else {
                return nil
            }
        }

        var buffer: CMSampleBuffer?
        let time = CMTime(value: CMTimeValue(start), timescale: CMTimeScale(Self.sampleRate))

        guard CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block, formatDescription: format,
                                                                   sampleCount: samples, presentationTimeStamp: time,
                                                                   packetDescriptions: nil, sampleBufferOut: &buffer) == noErr else {
            return nil
        }

        return buffer
    }
}

extension AVAssetWriter {

    /// Waits until the picture takes more, writing sound meanwhile. The writer interleaves the two, so the picture can be
    /// held up until the sound catches up with what the encoder is still holding. Then more sound is written, never
    /// waiting on it.
    func waitUntilReady(video: AVAssetWriterInput, sound: SoundTrack?, duration: Double, url: URL) async throws {
        while !video.isReadyForMoreMediaData {
            try self.checkWriting(url: url)

            if try sound?.appendWhileReady(until: duration, writer: self, url: url) != true {
                // All the sound is written: marked finished, so the writer stops holding the picture back
                // waiting for more.
                sound?.finishIfWritten(until: duration)
                try await Task.sleep(for: .milliseconds(2))
            }
        }
    }
}
