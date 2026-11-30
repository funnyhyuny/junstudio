import CoreMIDI
import JunStudioCore
import Synchronization

/// Receives every MIDI source as MIDI 1.0 and hands parsed events to `handler`
/// on CoreMIDI's thread. Reconnects when devices are plugged in.
final class MIDIInput: Sendable {
    private let client: MIDIClientRef
    private let port: MIDIPortRef
    private let setupChanged = Mutex<(@Sendable () -> Void)?>(nil)

    var onSetupChanged: (@Sendable () -> Void)? {
        get { setupChanged.withLock { $0 } }
        set { setupChanged.withLock { $0 = newValue } }
    }

    init(handler: @escaping @Sendable (MIDIEvent) -> Void) throws {
        var c = MIDIClientRef()
        let box = Mutex<MIDIInput?>(nil)
        var st = MIDIClientCreateWithBlock("JunStudio" as CFString, &c) { note in
            guard note.pointee.messageID == .msgSetupChanged else { return }
            box.withLock { $0 }.map { $0.connectAllSources(); $0.onSetupChanged?() }
        }
        guard st == noErr else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(st)) }
        var p = MIDIPortRef()
        st = MIDIInputPortCreateWithProtocol(c, "JunStudio In" as CFString, ._1_0, &p) { list, _ in
            for packet in list.unsafeSequence() {
                for e in MIDIEvent.events(ump: packet.words()) { handler(e) }
            }
        }
        guard st == noErr else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(st)) }
        client = c
        port = p
        box.withLock { $0 = self }
        connectAllSources()
    }

    func connectAllSources() {
        for i in 0..<MIDIGetNumberOfSources() {
            MIDIPortConnectSource(port, MIDIGetSource(i), nil)
        }
    }

    var sourceNames: [String] {
        (0..<MIDIGetNumberOfSources()).map { i in
            var name: Unmanaged<CFString>?
            MIDIObjectGetStringProperty(MIDIGetSource(i), kMIDIPropertyDisplayName, &name)
            return (name?.takeRetainedValue() as String?) ?? "MIDI \(i)"
        }
    }

    deinit {
        MIDIPortDispose(port)
        MIDIClientDispose(client)
    }
}
