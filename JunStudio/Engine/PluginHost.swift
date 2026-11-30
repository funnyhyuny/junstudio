import AVFoundation
import JunStudioCore

enum PluginError: Error { case badState }

/// Loads Audio Units and saves/restores their full state (spec 5.1, 5.3).
enum PluginHost {
    static func description(_ id: AUComponentID) throws -> AudioComponentDescription {
        AudioComponentDescription(componentType: try fourCC(id.type), componentSubType: try fourCC(id.subtype),
                                  componentManufacturer: try fourCC(id.manufacturer), componentFlags: 0, componentFlagsMask: 0)
    }

    /// In-process first (lowest latency); falls back to the default options once.
    @MainActor static func instantiate(_ id: AUComponentID) async throws -> AVAudioUnit {
        let d = try description(id)
        do {
            return try await AVAudioUnit.instantiate(with: d, options: .loadInProcess)
        } catch {
            return try await AVAudioUnit.instantiate(with: d, options: [])
        }
    }

    /// `fullStateForDocument ?? fullState` as a binary plist.
    static func state(of u: AVAudioUnit) throws -> Data {
        let s = u.auAudioUnit.fullStateForDocument ?? u.auAudioUnit.fullState ?? [:]
        return try PropertyListSerialization.data(fromPropertyList: s, format: .binary, options: 0)
    }

    static func restore(_ d: Data, into u: AVAudioUnit) throws {
        guard let s = try PropertyListSerialization.propertyList(from: d, format: nil) as? [String: Any] else {
            throw PluginError.badState
        }
        u.auAudioUnit.fullStateForDocument = s
    }
}
