import Foundation
import IOKit.pwr_mgt
import Testing
import TamarindApp
import TamarindCore
import TamarindSystem

@MainActor
struct ControlPanelTests {
    private actor Switch: SystemControl {
        private(set) var value = false
        private let error: ControlError?
        init(error: ControlError? = nil) { self.error = error }
        func isOn() -> Bool { value }
        func set(_ isOn: Bool) throws {
            if let error { throw error }
            value = isOn
        }
    }

    private actor Actions: SystemActionRunning {
        private(set) var ran: [SystemAction] = []
        func run(_ action: SystemAction) { ran.append(action) }
    }

    private final class Lock: InputLocking {
        let holdDuration: TimeInterval = 3
        let maximumDuration: TimeInterval = 300
        var error: ControlError?
        var onHold: (Bool) -> Void = { _ in }
        var onUnlock: (() -> Void)?
        func lock(onHold: @escaping (Bool) -> Void, onUnlock: @escaping () -> Void) throws {
            if let error { throw error }
            self.onHold = onHold
            self.onUnlock = onUnlock
        }
        func unlock() { onUnlock?(); onUnlock = nil }
    }

    private let awake = DisplayAwakeControl()
    private let icons = Switch()
    private let mute = Switch()
    private let actions = Actions()
    private let lock = Lock()

    private func panel(darkMode: Switch = Switch()) -> ControlPanel {
        ControlPanel(
            darkMode: darkMode, keepAwake: awake, hideDesktopIcons: icons, mute: mute,
            actions: actions, inputLock: lock)
    }

    private func assertionCount() -> Int {
        var byProcess: Unmanaged<CFDictionary>?
        IOPMCopyAssertionsByProcess(&byProcess)
        let all = byProcess?.takeRetainedValue() as? [Int: [[String: Any]]] ?? [:]
        return all[Int(getpid())]?.filter { ($0["AssertName"] as? String)?.contains("Tamarind") == true }.count ?? 0
    }

    @Test func switchesFollowTheRealState() async {
        let panel = panel()
        await panel.set(.mute, to: true)
        #expect(panel.isOn == [.darkMode: false, .keepAwake: false, .hideDesktopIcons: false, .mute: true])
        #expect(panel.failure == nil && !panel.isBusy)
    }

    @Test func modesSetTheirSwitches() async {
        let panel = panel()
        await panel.apply(.presentation)
        #expect(panel.isOn == [.darkMode: false, .keepAwake: true, .hideDesktopIcons: true, .mute: false])
        await panel.apply(.focus)
        #expect(panel.isOn[.darkMode] == true && panel.isOn[.mute] == true)
        await panel.set(.keepAwake, to: false)
    }

    @Test func missingPermissionIsReportedAndTheRestStillApplies() async {
        let panel = panel(darkMode: Switch(error: .automationNeeded))
        await panel.apply(.focus)
        #expect(panel.failure == .automationNeeded)
        #expect(panel.isOn[.mute] == true && panel.isOn[.darkMode] == false)
        await panel.run(.startScreenSaver)
        #expect(panel.failure == nil)
        #expect(await actions.ran == [.startScreenSaver])
    }

    /// One test, because assertions are counted for the whole process.
    @Test func displayAssertionIsReplacedExpiresAndIsReleased() async throws {
        let control = DisplayAwakeControl()
        let before = assertionCount()
        try await control.keepAwake(for: nil)
        try await control.keepAwake(for: 1)
        #expect(await control.isOn())
        #expect(await control.endDate() != nil)
        try await Task.sleep(for: .seconds(1.2))
        #expect(await !control.isOn())
        try await control.set(true)
        #expect(assertionCount() > 0)
        try await control.set(false)
        #expect(await !control.isOn())
        #expect(assertionCount() <= before + 1)
    }

    @Test func cleaningKeepsTheDisplayOnOnlyWhileLocked() async throws {
        let panel = panel()
        await panel.apply(.cleaning)
        #expect(panel.isInputLocked && panel.isOn[.keepAwake] == true)
        lock.onHold(true)
        let start = try #require(panel.exitHoldStart)
        #expect(panel.exitHoldProgress(at: start.addingTimeInterval(1.5)) == 0.5)
        #expect(panel.exitHoldProgress(at: start.addingTimeInterval(9)) == 1)
        lock.onHold(false)
        #expect(panel.exitHoldProgress(at: .now) == 0)
        lock.unlock()
        #expect(!panel.isInputLocked && !panel.isHoldingExitKeys)
        for _ in 0..<100 where panel.isOn[.keepAwake] == true { try await Task.sleep(for: .milliseconds(10)) }
        #expect(panel.isOn[.keepAwake] == false)
    }

    @Test func lockWithoutPermissionChangesNothing() async {
        lock.error = .accessibilityNeeded
        let panel = panel()
        await panel.lockInput()
        #expect(panel.failure == .accessibilityNeeded)
        #expect(!panel.isInputLocked && panel.isOn[.keepAwake] == false)
    }

    @Test func exitChordNeedsControlAndEscapeAlone() {
        var chord = ExitChord()
        chord.modifiersChanged(control: true)
        #expect(!chord.isHeld)
        chord.keyDown(ExitChord.escapeKeyCode, control: true)
        #expect(chord.isHeld)
        chord.keyDown(0, control: true)
        #expect(!chord.isHeld)
        chord.keyUp(0, control: true)
        #expect(chord.isHeld)
        chord.modifiersChanged(control: false)
        #expect(!chord.isHeld)
    }
}
