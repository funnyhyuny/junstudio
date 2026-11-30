// Renders the 24 drone loops (spec 5.5) from JunStudio's built-in synth:
// 2 sets × 12 keys, one root note each (the drone player adds fifth and octave), 30 s, AAC 256 kbps CAF.
// 30 s, not 60: the player decodes all 24 into memory (60 s would be about 550 MB of RAM).
//   set a: warm (Cathedral Pad, C3...B3)   set b: bright air (Shimmer Pad, C4...B4)
// The loop seam is an equal-power crossfade, so the file repeats without a click.
// Usage: swift run --package-path scripts/render-drones -c release RenderDrones JunStudio/Resources/Drones
import AVFoundation
import JunStudioCore

let sr = 48000.0
let loopSeconds = 30.0, fadeSeconds = 5.0, preRollSeconds = 10.0
let sets: [(name: String, preset: String, base: UInt8, reverbMix: Float)] = [
    ("a", "Cathedral Pad", 48, 45),
    ("b", "Shimmer Pad", 60, 55),
]

@MainActor func renderLoop(preset: String, note: UInt8, reverbMix: Float) async throws -> AVAudioPCMBuffer {
    let synth = try await PluginHost.instantiate(PadSynth.component)
    synth.auAudioUnit.fullState = ["preset": preset]
    let reverb = AVAudioUnitReverb()
    reverb.loadFactoryPreset(.cathedral)
    reverb.wetDryMix = reverbMix

    let e = AVAudioEngine()
    let f = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2)!
    try e.enableManualRenderingMode(.offline, format: f, maximumFrameCount: 4096)
    e.attach(synth); e.attach(reverb)
    e.connect(synth, to: reverb, format: f)
    e.connect(reverb, to: e.mainMixerNode, format: f)
    try e.start()
    (synth as! AVAudioUnitMIDIInstrument).startNote(note, withVelocity: 90, onChannel: 0)

    let pre = AVAudioFrameCount(preRollSeconds * sr)
    let n = AVAudioFrameCount(loopSeconds * sr), x = AVAudioFrameCount(fadeSeconds * sr)
    let raw = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: pre + n + x)!
    let chunk = AVAudioPCMBuffer(pcmFormat: e.manualRenderingFormat, frameCapacity: 4096)!
    while raw.frameLength < raw.frameCapacity {
        let want = min(4096, raw.frameCapacity - raw.frameLength)
        guard try e.renderOffline(want, to: chunk) == .success else { throw NSError(domain: "render", code: 1) }
        for c in 0..<2 {
            (raw.floatChannelData![c] + Int(raw.frameLength)).update(from: chunk.floatChannelData![c], count: Int(chunk.frameLength))
        }
        raw.frameLength += chunk.frameLength
    }
    e.stop()

    // out[i] = a[i] after the pre-roll; the first `x` samples fade in while the continuation a[n + i] fades out.
    let out = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: n)!
    out.frameLength = n
    var peak: Float = 0
    for c in 0..<2 {
        let a = raw.floatChannelData![c] + Int(pre), o = out.floatChannelData![c]
        for i in 0..<Int(n) {
            var v = a[i]
            if i < Int(x) {
                let t = Float(i) / Float(x) * .pi / 2
                v = a[i] * sinf(t) + a[Int(n) + i] * cosf(t)
            }
            o[i] = v
            peak = max(peak, abs(v))
        }
    }
    // Same loudness for every key: peak at -3 dBFS.
    let gain = peak > 0 ? 0.707 / peak : 1
    for c in 0..<2 { for i in 0..<Int(n) { out.floatChannelData![c][i] *= gain } }
    return out
}

@MainActor func main() async throws {
    PadSynth.register()
    let dir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: sr,
                                   AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000]
    for s in sets {
        for pc in 0..<12 {
            let buf = try await renderLoop(preset: s.preset, note: s.base + UInt8(pc), reverbMix: s.reverbMix)
            let url = dir.appendingPathComponent(String(format: "drone-%@-%02d.caf", s.name, pc))
            try? FileManager.default.removeItem(at: url)
            let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            try file.write(from: buf)
            print("wrote \(url.lastPathComponent)")
        }
    }
}

Task { @MainActor in
    do { try await main(); exit(0) } catch { print("ERROR", error); exit(1) }
}
RunLoop.main.run()
