import Foundation
import Testing
@testable import JunStudioCore

@Suite struct ModelTests {
    let specPatch = """
    {
      "name": "01-PAD Warm Sunday",
      "category": "pad",
      "layers": [
        {
          "component": { "type": "aumu", "subtype": "Vita", "manufacturer": "Tyte" },
          "state": "AAAA",
          "keyRange": [0, 127], "transpose": 0, "volumeDb": -6,
          "reverbSend": 0.4, "delaySend": 0.1,
          "buttons": ["MOD", "AIR", "LOW CUT"]
        }
      ],
      "macros": [
        { "knob": 3, "layer": 0, "parameter": 1234, "min": 0.2, "max": 0.9 }
      ],
      "lowCutHz": 120
    }
    """

    @Test func decodesSpecPatchExample() throws {
        let p = try JSONDecoder().decode(Patch.self, from: Data(specPatch.utf8))
        #expect(p.layers[0].keyRange == 0...127)
        #expect(p.layers[0].buttons == ["MOD", "AIR", "LOW CUT"])
        #expect(p.macros[0].knob == 3)
        #expect(p.lowCutHz == 120)
        try p.validate()
    }

    @Test func rejectsSevenLayers() throws {
        var p = try JSONDecoder().decode(Patch.self, from: Data(specPatch.utf8))
        p.layers = Array(repeating: p.layers[0], count: 7)
        #expect(throws: ModelError.self) { try p.validate() }
    }

    @Test func partOverridesUseStringKeys() throws {
        let json = """
        { "name": "Verse", "patch": "01-PAD Warm Sunday",
          "overrides": { "knobs": { "3": 0.55 }, "layerVolumeDb": { "0": -4 }, "buttons": { "0": [true, false, false] } } }
        """
        let part = try JSONDecoder().decode(Part.self, from: Data(json.utf8))
        #expect(part.overrides.knobs[3] == 0.55)
        #expect(part.overrides.buttons[0] == [true, false, false])
        let out = String(decoding: try JSONEncoder().encode(part), as: UTF8.self)
        #expect(out.contains("\"3\""))
    }

    @Test func pitchClassTransposeWraps() throws {
        #expect(PitchClass.g.transposed(2) == .a)
        #expect(PitchClass.c.transposed(-1) == .b)
        #expect(PitchClass.b.transposed(13) == .c)
        let enc = String(decoding: try JSONEncoder().encode(PitchClass.cSharp), as: UTF8.self)
        #expect(enc == "\"C#\"")
    }

    @Test func defaultsMatchSpec() {
        let s = AppSettings()
        #expect(s.droneTrigger == 36...47)
        #expect(s.bandLowCutHz == 120)
        #expect(s.bufferFrames == 128)
        #expect(SoundCategory.organ.defaultButtons == ["LESLIE FAST", "DRIVE", "PERC"])
        #expect(SoundCategory.ep.bus == .keys)
    }

    @Test func fourCCRejectsWrongLength() throws {
        #expect(try fourCC("Vita") == 0x5669_7461)
        #expect(throws: ModelError.self) { try fourCC("abc") }
    }

    @Test func partOverrideButtonsNormalizedToThree() throws {
        let json = #"{ "buttons": { "0": [true], "1": [true, false, true, true] } }"#
        let o = try JSONDecoder().decode(PartOverrides.self, from: Data(json.utf8))
        #expect(o.buttons[0] == [true, false, false])
        #expect(o.buttons[1] == [true, false, true])
    }
}
