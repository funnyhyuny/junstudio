import Testing
@testable import JunStudioCore

@Suite struct MusicMathTests {
    @Test func soundingKeyFollowsTranspose() {
        #expect(soundingKey(song: Song(title: "t", key: .g, tempo: 72, parts: []), transpose: 2) == .a)
        #expect(soundingKey(song: Song(title: "t", key: .g, tempo: 72, droneKey: .d, parts: []), transpose: 0) == .d)
    }

    @Test func fifthOctaveVoices() {
        #expect(droneVoices(key: .g, intervals: .fifthOctave) == [.init(file: .g, cents: 0), .init(file: .d, cents: 0), .init(file: .g, cents: 1200)])
        #expect(droneVoices(key: .g, intervals: .root) == [.init(file: .g, cents: 0)])
        #expect(Intervals(knob: 0.5) == .fifth)
        #expect(Intervals(knob: 0.1) == .root)
        #expect(Intervals(knob: 0.9) == .fifthOctave)
    }

    @Test func delayTimes() {
        #expect(delaySeconds(tempo: 120, .quarter) == 0.5)
        #expect(delaySeconds(tempo: 120, .dottedEighth) == 0.375)
    }

    @Test func latencyAt128() {
        let ms = outputLatencyMs(bufferFrames: 128, deviceLatency: 24, safetyOffset: 16, streamLatency: 0, sampleRate: 48000)
        #expect(abs(ms - 3.5) < 0.001)
    }

    @Test func dspLoadHalf() {
        #expect(abs(dspLoad(elapsedNanos: 1_333_333, frames: 128, sampleRate: 48000) - 0.5) < 0.001)
    }

    @Test func gainConversions() {
        #expect(abs(dbToGain(-6) - 0.501) < 0.001)
        #expect(gainToDb(0) == -160)
        #expect(abs(gainToDb(1)) < 0.0001)
    }

    @Test func fallbackPrograms() {
        #expect(fallbackProgram(for: .piano) == 0)
        #expect(fallbackProgram(for: .ep) == 4)
        #expect(fallbackProgram(for: .organ) == 16)
        #expect(fallbackProgram(for: .strings) == 48)
        #expect(fallbackProgram(for: .pad) == 89)
    }

    @Test func cpuThresholds() {
        #expect(cpuColor(0.69) == .ok)
        #expect(cpuColor(0.70) == .warn)
        #expect(cpuColor(0.85) == .danger)
    }
}
