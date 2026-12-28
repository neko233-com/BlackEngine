import AVFoundation
import Foundation

// Validate all offsets before allocating a single device buffer.
enum AudioBank {
    typealias Clips = [Int: AVAudioPCMBuffer]
    struct Clip {
        let id: Int
        let start: Int
        let frames: Int
    }

    static func layout(_ data: Data) throws -> [Clip] {
        guard (24...Feed.Channel.audio.limit).contains(data.count), data.count % 4 == 0,
              data.starts(with: "BAK1".utf8) else { throw PlayerError.audio }
        return try data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            func word(_ p: Int) -> Int {
                Int(UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: p, as: UInt32.self)))
            }
            let count = word(8)
            guard word(4) == 48000, (1...64).contains(count) else { throw PlayerError.audio }
            var clips: [Clip] = []
            var offset = 12, last = 0
            for i in 0..<count {
                guard offset + 8 <= raw.count else { throw PlayerError.audio }
                let id = word(offset), frames = word(offset+4)
                offset += 8
                guard id > last, id <= 65535, i > 0 || id == 1, (1...480000).contains(frames),
                      offset + frames*4 <= raw.count else { throw PlayerError.audio }
                clips.append(Clip(id: id, start: offset, frames: frames))
                offset += frames*4
                last = id
            }
            guard offset == raw.count else { throw PlayerError.audio }
            return clips
        }
    }

    static func decode(_ data: Data) throws -> Clips {
        let clips = try layout(data)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)
        else { throw PlayerError.audio }
        var bank: Clips = [:]
        try data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            for clip in clips {
                let n = AVAudioFrameCount(clip.frames)
                guard let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: n),
                      let channels = pcm.floatChannelData else { throw PlayerError.audio }
                pcm.frameLength = n
                for frame in 0..<clip.frames {
                    let p = clip.start + frame*4
                    channels[0][frame] = Float(raw.loadUnaligned(fromByteOffset: p, as: Int16.self)) / 32768
                    channels[1][frame] = Float(raw.loadUnaligned(fromByteOffset: p+2, as: Int16.self)) / 32768
                }
                bank[clip.id] = pcm
            }
        }
        return bank
    }
}

@MainActor
final class PlayerAudio {
    private let engine = AVAudioEngine()
    private var voices: [AVAudioPlayerNode] = []
    private var playing: [Int: AVAudioPCMBuffer] = [:]
    private var tickets: [Int: UInt64] = [:]
    private var serial: UInt64 = 0
    private(set) var baseline: AudioBank.Clips = [:]
    var bank: AudioBank.Clips = [:]

    init() {
        guard let url = Bundle.main.url(forResource: "default", withExtension: "beaudio") else { return }
        do {
            baseline = try AudioBank.decode(Data(contentsOf: url, options: .mappedIfSafe))
            bank = baseline
        } catch { GameLogger.write(.warn, "BlackEngine: rejected bundled audio: \(error)") }
    }

    func play(_ id: Int) {
#if targetEnvironment(simulator)
        _ = id
        return
#else
        guard let pcm = bank[id] else { return }
        if !engine.isRunning {
            suspend()
            let output = engine.outputNode.outputFormat(forBus: 0)
            guard output.channelCount > 0, output.sampleRate > 0 else {
                GameLogger.write(.warn, "BlackEngine: audio output unavailable")
                return
            }
            if voices.isEmpty {
                for _ in 0..<8 {
                    let node = AVAudioPlayerNode()
                    engine.attach(node)
                    engine.connect(node, to: engine.mainMixerNode, format: pcm.format)
                    voices.append(node)
                }
            }
            do { try engine.start() }
            catch { GameLogger.write(.error, "BlackEngine: audio start failed: \(error)"); return }
        }
        // Drop excess taps rather than stealing a live voice during a bank swap.
        guard let slot = voices.indices.first(where: { playing[$0] == nil }) else { return }
        let node = voices[slot]
        serial &+= 1
        let ticket = serial
        tickets[slot] = ticket
        playing[slot] = pcm
        node.scheduleBuffer(pcm, at: nil, options: [], completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.tickets[slot] == ticket else { return }
                self.tickets[slot] = nil
                self.playing[slot] = nil
            }
        }
        if !node.isPlaying { node.play() }
#endif
    }

    func suspend() {
        tickets.removeAll(keepingCapacity: true)
        for node in voices { node.stop() }
        engine.stop()
        playing.removeAll(keepingCapacity: true)
    }
}
