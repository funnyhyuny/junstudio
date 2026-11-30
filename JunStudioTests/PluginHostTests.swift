import AVFoundation
import Testing
import JunStudioCore
@testable import JunStudio

@MainActor @Suite struct PluginHostTests {
    let sampler = AUComponentID(type: "aumu", subtype: "samp", manufacturer: "appl")

    @Test func instantiatesAppleSampler() async throws {
        let u = try await PluginHost.instantiate(sampler)
        #expect(u.auAudioUnit.componentName?.isEmpty == false)
    }

    @Test func stateRoundTrips() async throws {
        let u = try await PluginHost.instantiate(sampler)
        let data = try PluginHost.state(of: u)
        #expect(!data.isEmpty)
        let v = try await PluginHost.instantiate(sampler)
        try PluginHost.restore(data, into: v)
    }

    @Test func unknownComponentThrows() async {
        await #expect(throws: (any Error).self) {
            _ = try await PluginHost.instantiate(AUComponentID(type: "aumu", subtype: "ZZZZ", manufacturer: "ZZZZ"))
        }
    }

    @Test func defaultOutputHasName() throws {
        let id = try #require(DeviceInfo.defaultOutput())
        #expect(!DeviceInfo.name(id).isEmpty)
        let l = DeviceInfo.latencyFrames(id)
        #expect(l.device >= 0 && l.safety >= 0)
    }
}
