import AudioToolbox
import JunStudioCore

/// Wraps an AU's `scheduleMIDIEventBlock`. Apple documents the block as safe to call
/// from any thread, including the MIDI thread, so it is shared as Sendable.
struct MIDISender: @unchecked Sendable {
    let block: AUScheduleMIDIEventBlock

    func send(_ e: MIDIEvent, at time: AUEventSampleTime = AUEventSampleTimeImmediate) {
        let b = e.bytes
        guard !b.isEmpty else { return }
        b.withUnsafeBufferPointer { block(time, 0, b.count, $0.baseAddress!) }
    }
}
