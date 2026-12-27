import AppKit
import TamarindCore

/// Swallows all input with an event tap. The tap belongs to this process, so input returns even if the app crashes.
@MainActor
public final class LocalInputLock: InputLocking {
    public let holdDuration: TimeInterval = 3
    /// Password fields can hide the exit keys from the tap, so the lock must never depend on them alone.
    public let maximumDuration: TimeInterval = 5 * 60

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var chord = ExitChord()
    private var holdTask: Task<Void, Never>?
    private var expiryTask: Task<Void, Never>?
    private var onHold: (Bool) -> Void = { _ in }
    private var onUnlock: () -> Void = {}

    public init() {}

    public func lock(onHold: @escaping (Bool) -> Void, onUnlock: @escaping () -> Void) throws {
        guard tap == nil else { return }
        // The literal is the value of kAXTrustedCheckOptionPrompt, which Swift 6 sees as shared mutable state.
        guard AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) else {
            throw ControlError.accessibilityNeeded
        }
        let callback: CGEventTapCallBack = { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            let control = event.flags.contains(.maskControl)
            let address = UInt(bitPattern: context)
            // The tap's source is on the main run loop.
            MainActor.assumeIsolated {
                let lock = Unmanaged<LocalInputLock>.fromOpaque(UnsafeRawPointer(bitPattern: address)!)
                lock.takeUnretainedValue().handle(type, keyCode: keyCode, control: control)
            }
            return nil
        }
        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: .max, callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { throw ControlError.accessibilityNeeded }

        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        self.tap = tap
        self.source = source
        self.onHold = onHold
        self.onUnlock = onUnlock
        chord = ExitChord()
        expiryTask = Task { [weak self, maximumDuration] in
            try? await Task.sleep(for: .seconds(maximumDuration))
            if !Task.isCancelled { self?.unlock() }
        }
    }

    public func unlock() {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        CFMachPortInvalidate(tap)
        self.tap = nil
        source = nil
        holdTask?.cancel()
        holdTask = nil
        expiryTask?.cancel()
        expiryTask = nil
        let finished = onUnlock
        onHold = { _ in }
        onUnlock = {}
        finished()
    }

    private func handle(_ type: CGEventType, keyCode: Int64, control: Bool) {
        switch type {
        case .keyDown: chord.keyDown(keyCode, control: control)
        case .keyUp: chord.keyUp(keyCode, control: control)
        case .flagsChanged: chord.modifiersChanged(control: control)
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // Key releases may have been missed meanwhile.
            chord = ExitChord()
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        default: return
        }
        updateHold()
    }

    private func updateHold() {
        guard chord.isHeld != (holdTask != nil) else { return }
        onHold(chord.isHeld)
        holdTask?.cancel()
        holdTask = nil
        guard chord.isHeld else { return }
        holdTask = Task { [weak self, holdDuration] in
            try? await Task.sleep(for: .seconds(holdDuration))
            if !Task.isCancelled { self?.unlock() }
        }
    }
}
