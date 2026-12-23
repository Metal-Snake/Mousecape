import Foundation
import Testing
import MousecloakCore

@Suite(.serialized) struct EngineLockTests {
    /// The lock file of the engine, opened as another process would.
    private func openLockFile() -> Int32 {
        var folder = [CChar](repeating: 0, count: Int(PATH_MAX))
        confstr(_CS_DARWIN_USER_TEMP_DIR, &folder, folder.count)
        return open(folder.withUnsafeBufferPointer { String(cString: $0.baseAddress!) } + "/com.alexzielenski.mousecape.lock", O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
    }

    @Test func cursorLockNestsAndReturnsTheResult() {
        #expect(MCWithCursorLock { MCWithCursorLock { true } })
        #expect(!MCWithCursorLock { false })
    }

    /// While the lock is held here, no other holder gets it; afterwards it is free again.
    @Test func cursorLockExcludesOthers() {
        let other = openLockFile()
        defer { close(other) }
        #expect(MCWithCursorLock { MCWithCursorLock { true } && flock(other, LOCK_EX | LOCK_NB) != 0 })
        #expect(flock(other, LOCK_EX | LOCK_NB) == 0)
    }

    @Test func cursorLockWaitsForAnotherHolder() {
        let other = openLockFile()
        #expect(flock(other, LOCK_EX) == 0)
        let start = Date()
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { close(other) }
        #expect(MCWithCursorLock { true })
        #expect(Date().timeIntervalSince(start) >= 0.29)
    }

    /// With fast user switching the agent hears of other users and the login window too.
    @Test func agentActsForItsOwnUserOnly() {
        #expect(MCIsOwnConsoleUser(NSUserName()))
        #expect(!MCIsOwnConsoleUser(NSUserName() + "2"))
        #expect(!MCIsOwnConsoleUser("loginwindow"))
        #expect(!MCIsOwnConsoleUser(nil))
    }

    /// Refused before the window server is asked, so the scale on screen stays.
    @Test(arguments: [Float.nan, -1, 0, 33, .infinity])
    func unusableScalesAreRefused(scale: Float) {
        #expect(!setCursorScale(scale))
    }
}
