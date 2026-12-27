import Foundation

public enum SystemSwitch: String, Sendable, CaseIterable {
    case darkMode
    case keepAwake
    case hideDesktopIcons
    case mute
}

public enum SystemAction: String, Sendable, CaseIterable {
    case startScreenSaver
    case emptyTrash
}

public enum ControlError: Error, Sendable, Equatable {
    case accessibilityNeeded
    case automationNeeded
    /// The hardware has nothing to switch, such as a display without a mute control.
    case unsupported
    case failed(String)
}

/// One on/off setting of the Mac.
public protocol SystemControl: Sendable {
    func isOn() async throws -> Bool
    func set(_ isOn: Bool) async throws
}

public protocol KeepAwakeControl: SystemControl {
    /// Keeps the display on for `duration`, or until switched off when `nil`.
    func keepAwake(for duration: TimeInterval?) async throws
    /// When a timed session ends.
    func endDate() async -> Date?
}

public protocol SystemActionRunning: Sendable {
    func run(_ action: SystemAction) async throws
}

/// Blocks the keyboard, the trackpad and the mouse so they can be wiped.
@MainActor
public protocol InputLocking: AnyObject {
    /// How long the exit keys must be held.
    var holdDuration: TimeInterval { get }
    /// When the lock opens by itself.
    var maximumDuration: TimeInterval { get }
    /// `onHold` reports whether the exit keys are being held; `onUnlock` runs once input is back.
    func lock(onHold: @escaping (Bool) -> Void, onUnlock: @escaping () -> Void) throws
    func unlock()
}

/// Recognizes Control + Escape held on their own. Any other key, as from a wiping cloth, breaks the hold.
public struct ExitChord: Sendable {
    public static let escapeKeyCode: Int64 = 53
    private var pressedKeys: Set<Int64> = []
    private var isControlDown = false

    public init() {}

    public var isHeld: Bool { isControlDown && pressedKeys == [Self.escapeKeyCode] }

    public mutating func keyDown(_ keyCode: Int64, control: Bool) {
        pressedKeys.insert(keyCode)
        isControlDown = control
    }

    public mutating func keyUp(_ keyCode: Int64, control: Bool) {
        pressedKeys.remove(keyCode)
        isControlDown = control
    }

    public mutating func modifiersChanged(control: Bool) {
        isControlDown = control
    }
}
