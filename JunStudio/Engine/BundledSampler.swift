import AVFoundation
import JunStudioCore

/// Sampled instruments shipped as SF2 in `Resources/Pianos` (fetched by `scripts/fetch-pianos.sh`).
/// A layer picks one by giving the Apple sampler component a state of `["sf2": file name, "program": n]`.
enum BundledSampler {
    struct Bank: Equatable { let file: String; let program: UInt8 }

    static func bank(in state: Data?) -> Bank? {
        guard let state,
              let p = try? PropertyListSerialization.propertyList(from: state, format: nil) as? [String: Any],
              let file = p["sf2"] as? String else { return nil }
        return Bank(file: file, program: UInt8(clamping: p["program"] as? Int ?? 0))
    }

    static func url(_ file: String) -> URL? {
        Bundle.main.url(forResource: file, withExtension: nil, subdirectory: "Pianos")
    }

    /// Call after the sampler is attached to an engine. Throws when the bank is missing.
    @MainActor static func load(_ s: AVAudioUnitSampler, _ bank: Bank) throws {
        guard let u = url(bank.file) else { throw PluginError.badState }
        try s.loadSoundBankInstrument(at: u, program: bank.program,
                                      bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB), bankLSB: UInt8(kAUSampler_DefaultBankLSB))
    }
}
