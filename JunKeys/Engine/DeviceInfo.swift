import CoreAudio
import Foundation

/// CoreAudio output device helpers: name, UID, buffer size, latency, overload counting.
enum DeviceInfo {
    private static func address(_ sel: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func get<T: BitwiseCopyable>(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, _ initial: T) -> T? {
        var addr = address(sel, scope)
        var value = initial
        var size = UInt32(MemoryLayout<T>.size)
        let st = AudioObjectGetPropertyData(obj, &addr, 0, nil, &size, &value)
        return st == noErr ? value : nil
    }

    private static func string(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector) -> String {
        var addr = address(sel)
        var size = UInt32(MemoryLayout<CFString?>.size)
        var value: Unmanaged<CFString>?
        let st = AudioObjectGetPropertyData(obj, &addr, 0, nil, &size, &value)
        guard st == noErr, let v = value else { return "" }
        return v.takeRetainedValue() as String
    }

    static func defaultOutput() -> AudioDeviceID? {
        guard let id = get(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, AudioDeviceID(0)),
              id != kAudioObjectUnknown else { return nil }
        return id
    }

    static func name(_ id: AudioDeviceID) -> String { string(id, kAudioObjectPropertyName) }
    static func uid(_ id: AudioDeviceID) -> String { string(id, kAudioDevicePropertyDeviceUID) }

    /// All devices with output channels: (id, name, uid).
    static func outputs() -> [(id: AudioDeviceID, name: String, uid: String)] {
        var addr = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.filter { outputChannels($0) > 0 }.map { ($0, name($0), uid($0)) }
    }

    static func outputChannels(_ id: AudioDeviceID) -> Int {
        var addr = address(kAudioDevicePropertyStreamConfiguration, kAudioObjectPropertyScopeOutput)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size) == noErr, size > 0 else { return 0 }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, raw) == noErr else { return 0 }
        let list = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return list.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    static func setBufferFrames(_ n: UInt32, _ id: AudioDeviceID) throws {
        var addr = address(kAudioDevicePropertyBufferFrameSize)
        var v = n
        let st = AudioObjectSetPropertyData(id, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &v)
        if st != noErr { throw NSError(domain: NSOSStatusErrorDomain, code: Int(st)) }
    }

    static func setSampleRate(_ rate: Double, _ id: AudioDeviceID) throws {
        guard nominalSampleRate(id) != rate else { return }
        var addr = address(kAudioDevicePropertyNominalSampleRate)
        var v = Float64(rate)
        let st = AudioObjectSetPropertyData(id, &addr, 0, nil, UInt32(MemoryLayout<Float64>.size), &v)
        if st != noErr { throw NSError(domain: NSOSStatusErrorDomain, code: Int(st)) }
    }

    static func bufferFrames(_ id: AudioDeviceID) -> Int {
        Int(get(id, kAudioDevicePropertyBufferFrameSize, kAudioObjectPropertyScopeGlobal, UInt32(0)) ?? 0)
    }

    static func nominalSampleRate(_ id: AudioDeviceID) -> Double {
        get(id, kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal, Float64(0)) ?? 0
    }

    /// Output-scope latencies in frames.
    static func latencyFrames(_ id: AudioDeviceID) -> (device: Int, safety: Int, stream: Int) {
        let out = kAudioObjectPropertyScopeOutput
        let device = Int(get(id, kAudioDevicePropertyLatency, out, UInt32(0)) ?? 0)
        let safety = Int(get(id, kAudioDevicePropertySafetyOffset, out, UInt32(0)) ?? 0)
        var stream = 0
        if let s = get(id, kAudioDevicePropertyStreams, out, AudioStreamID(0)), s != 0 {
            stream = Int(get(s, kAudioStreamPropertyLatency, kAudioObjectPropertyScopeGlobal, UInt32(0)) ?? 0)
        }
        return (device, safety, stream)
    }

    final class Listener: @unchecked Sendable {
        let id: AudioObjectID
        var addr: AudioObjectPropertyAddress
        let block: AudioObjectPropertyListenerBlock
        init(id: AudioObjectID, addr: AudioObjectPropertyAddress, block: @escaping AudioObjectPropertyListenerBlock) {
            self.id = id; self.addr = addr; self.block = block
            AudioObjectAddPropertyListenerBlock(id, &self.addr, DispatchQueue.global(qos: .utility), block)
        }
        deinit { AudioObjectRemovePropertyListenerBlock(id, &addr, DispatchQueue.global(qos: .utility), block) }
    }

    /// Calls `handler` on every processor overload (dropout). Keep the returned object alive.
    static func onOverload(_ id: AudioDeviceID, _ handler: @escaping @Sendable () -> Void) -> AnyObject {
        Listener(id: id, addr: address(kAudioDeviceProcessorOverload)) { _, _ in handler() }
    }
}
