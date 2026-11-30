// Writes 24 development drone loops (2 sets × 12 keys, 10 s, root + fifth sine chord)
// as AAC CAF: drone-<set>-<pitch class 00-11>.caf. Real drones replace them later (P4a).
// Usage: swift scripts/make-dev-drones.swift <output dir>
import AVFoundation

let dir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
let sr = 48000.0, seconds = 10.0
let fmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2)!
let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: sr, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000]

for (set, base) in [("a", 48.0), ("b", 60.0)] {
    for pc in 0..<12 {
        let root = 440 * pow(2, (base + Double(pc) - 69) / 12)
        // Whole cycles over the loop so the seam does not click.
        let f1 = (root * seconds).rounded() / seconds, f2 = (root * 1.5 * seconds).rounded() / seconds
        let n = AVAudioFrameCount(sr * seconds)
        let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: n)!
        buf.frameLength = n
        for i in 0..<Int(n) {
            let t = Double(i) / sr
            let v = Float(0.12 * sin(2 * .pi * f1 * t) + 0.08 * sin(2 * .pi * f2 * t))
            buf.floatChannelData![0][i] = v
            buf.floatChannelData![1][i] = v
        }
        let url = dir.appendingPathComponent(String(format: "drone-%@-%02d.caf", set, pc))
        try? FileManager.default.removeItem(at: url)
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        try file.write(from: buf)
    }
}
print("wrote 24 files to \(dir.path)")
