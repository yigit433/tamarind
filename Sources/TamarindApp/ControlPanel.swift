import Foundation
import Observation
import TamarindCore

public enum QuickMode: String, Sendable, CaseIterable {
    /// Keeps the display on and hides the desktop icons.
    case presentation
    /// Dark mode and no sound.
    case focus
    /// Keeps the display on and locks the input.
    case cleaning
}

/// State behind the switches, modes and actions of the menu.
@MainActor
@Observable
public final class ControlPanel {
    public private(set) var isOn: [SystemSwitch: Bool] = [:]
    public private(set) var awakeUntil: Date?
    /// When the locked input returns by itself; `nil` while nothing is locked.
    public private(set) var inputLockEnd: Date?
    /// Since when the exit keys are being held.
    public private(set) var exitHoldStart: Date?
    public private(set) var isBusy = false
    public private(set) var failure: ControlError?

    private let controls: [SystemSwitch: any SystemControl]
    private let keepAwake: any KeepAwakeControl
    private let actions: any SystemActionRunning
    private let inputLock: any InputLocking
    private var expiryTask: Task<Void, Never>?

    public init(
        darkMode: any SystemControl,
        keepAwake: any KeepAwakeControl,
        hideDesktopIcons: any SystemControl,
        mute: any SystemControl,
        actions: any SystemActionRunning,
        inputLock: any InputLocking
    ) {
        self.controls = [
            .darkMode: darkMode, .keepAwake: keepAwake, .hideDesktopIcons: hideDesktopIcons, .mute: mute,
        ]
        self.keepAwake = keepAwake
        self.actions = actions
        self.inputLock = inputLock
    }

    public var isInputLocked: Bool { inputLockEnd != nil }
    public var isHoldingExitKeys: Bool { exitHoldStart != nil }

    /// How much of the hold is done, from 0 to 1.
    public func exitHoldProgress(at date: Date) -> Double {
        guard let exitHoldStart else { return 0 }
        return min(1, max(0, date.timeIntervalSince(exitHoldStart) / inputLock.holdDuration))
    }

    /// Reads the real state, which other apps and System Settings can change too.
    public func refresh() async {
        for (id, control) in controls {
            isOn[id] = try? await control.isOn()
        }
        awakeUntil = await keepAwake.endDate()
        expiryTask?.cancel()
        guard let awakeUntil else { return }
        expiryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, awakeUntil.timeIntervalSinceNow) + 0.1))
            if !Task.isCancelled { await self?.refresh() }
        }
    }

    public func set(_ id: SystemSwitch, to isOn: Bool) async {
        await perform { try await self.controls[id]?.set(isOn) }
    }

    /// `nil` keeps the display on until switched off.
    public func keepAwake(for duration: TimeInterval?) async {
        await perform { try await self.keepAwake.keepAwake(for: duration) }
    }

    public func run(_ action: SystemAction) async {
        await perform { try await self.actions.run(action) }
    }

    public func apply(_ mode: QuickMode) async {
        switch mode {
        case .presentation:
            await perform {
                try await self.keepAwake.keepAwake(for: nil)
                try await self.controls[.hideDesktopIcons]?.set(true)
            }
        case .focus:
            await perform {
                // Muting needs no permission, so it must not wait for one.
                try await self.controls[.mute]?.set(true)
                try await self.controls[.darkMode]?.set(true)
            }
        case .cleaning:
            await lockInput()
        }
    }

    /// Locks the input and keeps the display on until it is unlocked.
    public func lockInput() async {
        guard !isInputLocked else { return }
        await perform {
            let wasAwake = try await self.keepAwake.isOn()
            try self.inputLock.lock(
                onHold: { [weak self] in self?.exitHoldStart = $0 ? Date() : nil },
                onUnlock: { [weak self] in self?.inputUnlocked(restoringSleep: !wasAwake) }
            )
            self.inputLockEnd = Date(timeIntervalSinceNow: self.inputLock.maximumDuration)
            if !wasAwake { try? await self.keepAwake.set(true) }
        }
    }

    private func inputUnlocked(restoringSleep: Bool) {
        inputLockEnd = nil
        exitHoldStart = nil
        Task {
            if restoringSleep { try? await keepAwake.set(false) }
            await refresh()
        }
    }

    private func perform(_ work: () async throws -> Void) async {
        guard !isBusy else { return }
        isBusy = true
        failure = nil
        do {
            try await work()
        } catch let error as ControlError {
            failure = error
        } catch {
            failure = .failed(error.localizedDescription)
        }
        await refresh()
        isBusy = false
    }
}
