import IOKit.pwr_mgt

/// Keeps the Mac and display awake while worship lock is on (spec 5.6.6).
final class PowerAssertion {
    private var id: IOPMAssertionID = 0
    private(set) var active = false

    func begin() {
        guard !active else { return }
        active = IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleDisplaySleep as CFString,
                                             IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                             "JunStudio 예배 잠금" as CFString, &id) == kIOReturnSuccess
    }

    func end() {
        guard active else { return }
        IOPMAssertionRelease(id)
        active = false
    }

    deinit { if active { IOPMAssertionRelease(id) } }
}
