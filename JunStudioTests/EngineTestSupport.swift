import AVFoundation
import Foundation
import JunStudioCore
@testable import JunStudio

enum TestPatches {
    static func library() -> PatchLibrary {
        let dir = Bundle(for: AnchorClass.self).url(forResource: "Patches", withExtension: nil)
            ?? Bundle.main.url(forResource: "Patches", withExtension: nil)!
        return PatchLibrary(bundled: dir, user: URL(fileURLWithPath: "/nonexistent"))
    }

    static func song(_ patches: [String]) -> Song {
        Song(title: "Test", key: .g, tempo: 72, parts: patches.enumerated().map { Part(name: "P\($0.offset)", patch: $0.element) })
    }

    static func rms(_ b: AVAudioPCMBuffer, from: Double = 0, to: Double? = nil) -> Float {
        let sr = b.format.sampleRate
        let start = Int(from * sr), end = min(Int(b.frameLength), Int((to ?? Double(b.frameLength) / sr) * sr))
        guard end > start, let ch = b.floatChannelData else { return -160 }
        var sum: Float = 0
        for c in 0..<Int(b.format.channelCount) { for i in start..<end { sum += ch[c][i] * ch[c][i] } }
        return gainToDb(sqrt(sum / Float((end - start) * Int(b.format.channelCount))))
    }
}

final class AnchorClass {}

