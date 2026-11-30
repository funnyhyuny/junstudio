import AVFoundation
import JunStudioCore

/// macOS built-in General MIDI bank as emergency / development sound (spec 5.1.4).
enum FallbackSound {
    static let bankURL = URL(fileURLWithPath: "/System/Library/Components/CoreAudio.component/Contents/Resources/gs_instruments.dls")

    static func isAppleSampler(_ id: AUComponentID) -> Bool {
        id.type == "aumu" && id.subtype == "samp" && id.manufacturer == "appl"
    }

    /// Call after the sampler is attached to an engine.
    @MainActor static func load(_ s: AVAudioUnitSampler, _ category: SoundCategory) throws {
        try s.loadSoundBankInstrument(at: bankURL, program: fallbackProgram(for: category),
                                      bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB), bankLSB: UInt8(kAUSampler_DefaultBankLSB))
    }
}
