import AVFoundation
import Testing
import JunStudioCore
@testable import JunStudio

@MainActor @Suite(.serialized) struct DronePlayerTests {
    static var droneFolder: URL {
        Bundle(for: AnchorClass.self).url(forResource: "Drones", withExtension: nil)
            ?? Bundle.main.url(forResource: "Drones", withExtension: nil)!
    }

    func make(folder: URL = droneFolder) throws -> (AudioEngine, DronePlayer) {
        let e = AudioEngine(mode: .offline(sampleRate: 48000, maxFrames: 4096))
        try e.start(settings: AppSettings())
        let d = DronePlayer(engine: e.engine, output: e.droneInput, shimmer: e.shimmerInput, folder: folder, autoFade: false)
        return (e, d)
    }

    @Test func loadsAllFiles() throws {
        let (_, d) = try make()
        #expect(d.load())
        #expect(d.available)
    }

    @Test func crossfadeEndsOnNewKey() throws {
        let (e, d) = try make()
        #expect(d.load())
        d.play(key: .g, state: DroneState())
        #expect(d.fading?.to == .g)
        d.advanceFade(seconds: 2.1)
        #expect(TestPatches.rms(try e.renderOffline(seconds: 0.5)) > -60)
        d.play(key: .a, state: DroneState())
        #expect(d.fading?.to == .a)
        #expect(d.fading?.from == .g)
        d.advanceFade(seconds: 2.1)
        #expect(d.fading == nil)
        #expect(d.playingKeys == [.a])
    }

    @Test func offStopsSound() throws {
        let (e, d) = try make()
        #expect(d.load())
        d.play(key: .c, state: DroneState())
        d.advanceFade(seconds: 2.1)
        #expect(TestPatches.rms(try e.renderOffline(seconds: 0.3)) > -60)
        d.play(key: nil, state: DroneState())
        d.advanceFade(seconds: 2.1)
        #expect(d.playingKeys.isEmpty)
        #expect(TestPatches.rms(try e.renderOffline(seconds: 0.5), from: 0.2) < -90)
    }

    @Test func missingFilesUnavailable() throws {
        let empty = FileManager.default.temporaryDirectory.appendingPathComponent("jk-empty-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        let (_, d) = try make(folder: empty)
        #expect(!d.load())
        #expect(!d.available)
        d.play(key: .c, state: DroneState())
        #expect(d.playingKeys.isEmpty)
    }
}
