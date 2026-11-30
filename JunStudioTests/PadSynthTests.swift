import AVFoundation
import Testing
import JunStudioCore
@testable import JunStudio

@MainActor @Suite(.serialized) struct PadSynthTests {
    func makeEngine() throws -> AudioEngine {
        let e = AudioEngine(mode: .offline(sampleRate: 48000, maxFrames: 4096))
        try e.start(settings: AppSettings())
        return e
    }

    /// Bundled patches made by scripts/make-padstudio.py: built-in synth or bundled SF2 piano layers.
    func padStudioPatches(_ lib: PatchLibrary) -> [Patch] {
        lib.all.filter { $0.layers.allSatisfy { $0.component == PadSynth.component || BundledSampler.bank(in: $0.state) != nil } }
    }

    @Test func everyPadStudioPatchLoadsAndSounds() async throws {
        let lib = TestPatches.library()
        #expect(lib.problems.isEmpty)
        let patches = padStudioPatches(lib)
        #expect(patches.count >= 127)
        #expect(lib.all.count >= 80)   // spec 6: 80 patches
        for p in patches {
            let e = try makeEngine()
            let rig = await e.loadRig(song: TestPatches.song([p.name]), index: 0, library: lib)
            _ = e.activate(part: 0, rig: rig, patch: p, overrides: .init(), globalTranspose: 0)
            for s in rig.slots[0] {
                #expect(!s.isBackup, "\(p.name) layer \(s.layerIndex) fell back to GM")
                let note = min(max(64, s.spec.keyRange.lowerBound), s.spec.keyRange.upperBound)
                e.send([.layer(slot: s.id, event: .noteOn(channel: 0, note: note, velocity: 100))])
            }
            let b = try e.renderOffline(seconds: 1.5)
            #expect(TestPatches.rms(b) > -60, "\(p.name) is silent")
        }
    }

    @Test func sampledPianosAreBundled() {
        for f in ["YDP-GrandPiano-20160804.sf2", "UprightPianoKW-20220221.sf2"] {
            #expect(BundledSampler.url(f) != nil, "\(f) missing: run scripts/fetch-pianos.sh")
        }
    }

    @Test func stateRoundTrips() async throws {
        PadSynth.register()
        let u = try await PluginHost.instantiate(PadSynth.component)
        u.auAudioUnit.fullState = ["preset": "Glass Pad", "params": ["cutoff": 0.9]]
        let data = try PluginHost.state(of: u)
        let v = try await PluginHost.instantiate(PadSynth.component)
        try PluginHost.restore(data, into: v)
        #expect(v.auAudioUnit.fullState?["preset"] as? String == "Glass Pad")
        let cutoff = try #require(v.auAudioUnit.parameterTree?.parameter(withAddress: AUParameterAddress(PadParam.cutoff.rawValue)))
        #expect(abs(cutoff.value - 0.9) < 1e-6)
    }

    @Test func noteOffFadesToSilence() async throws {
        let lib = TestPatches.library()
        let p = try #require(lib["Sub Bass"])   // no reverb or delay send, short release
        let e = try makeEngine()
        let rig = await e.loadRig(song: TestPatches.song([p.name]), index: 0, library: lib)
        _ = e.activate(part: 0, rig: rig, patch: p, overrides: .init(), globalTranspose: 0)
        let slot = rig.slots[0][0]
        e.send([.layer(slot: slot.id, event: .noteOn(channel: 0, note: 48, velocity: 100))])
        #expect(TestPatches.rms(try e.renderOffline(seconds: 0.5)) > -50)
        e.send([.layer(slot: slot.id, event: .noteOff(channel: 0, note: 48))])
        _ = try e.renderOffline(seconds: 1.5)
        #expect(TestPatches.rms(try e.renderOffline(seconds: 0.5)) < -70)
    }
}
