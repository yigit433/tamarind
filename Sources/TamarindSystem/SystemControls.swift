import AppKit
import CoreAudio
import Foundation
import IOKit.pwr_mgt
import TamarindCore

/// macOS has no public API for changing the appearance, so System Events does it.
public final class DarkModeControl: SystemControl {
    public init() {}

    public func isOn() -> Bool {
        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        let style = CFPreferencesCopyAppValue("AppleInterfaceStyle" as CFString, kCFPreferencesAnyApplication)
        return style as? String == "Dark"
    }

    public func set(_ isOn: Bool) async throws {
        try await AppleScriptRunner.run(
            "tell application \"System Events\" to tell appearance preferences to set dark mode to \(isOn)")
    }
}

/// Holds a power assertion, which macOS drops by itself when it expires or the app quits.
public actor DisplayAwakeControl: KeepAwakeControl {
    private var assertion: IOPMAssertionID?
    private var end: Date?

    public init() {}

    public func isOn() -> Bool {
        if let end, end <= Date() { release() }
        return assertion != nil
    }

    public func endDate() -> Date? { isOn() ? end : nil }

    public func set(_ isOn: Bool) throws {
        if isOn { try keepAwake(for: nil) } else { release() }
    }

    public func keepAwake(for duration: TimeInterval?) throws {
        var new = IOPMAssertionID(0)
        let status = IOPMAssertionCreateWithDescription(
            kIOPMAssertPreventUserIdleDisplaySleep as CFString, "Tamarind keeps the display awake" as CFString,
            nil, nil, nil, duration ?? 0, kIOPMAssertionTimeoutActionRelease as CFString, &new)
        guard status == kIOReturnSuccess else { throw ControlError.failed("IOKit error \(status)") }
        // The old assertion goes only after the new one holds.
        release()
        assertion = new
        end = duration.map { Date(timeIntervalSinceNow: $0) }
    }

    private func release() {
        if let assertion { IOPMAssertionRelease(assertion) }
        assertion = nil
        end = nil
    }
}

/// The "Show Items On Desktop" setting of macOS 14, which applies without restarting Finder.
public final class DesktopIconsControl: SystemControl {
    private static let windowManager = "com.apple.WindowManager"
    private static let hideIcons = "StandardHideDesktopIcons"
    /// Older tools, Modus included, hide the icons with this one.
    private static let finder = "com.apple.finder"
    private static let createDesktop = "CreateDesktop"

    public init() {}

    public func isOn() -> Bool {
        CFPreferencesAppSynchronize(Self.windowManager as CFString)
        return CFPreferencesGetAppBooleanValue(Self.hideIcons as CFString, Self.windowManager as CFString, nil) || isHiddenByFinder()
    }

    public func set(_ isOn: Bool) async throws {
        CFPreferencesSetAppValue(Self.hideIcons as CFString, isOn as CFBoolean, Self.windowManager as CFString)
        guard CFPreferencesAppSynchronize(Self.windowManager as CFString) else {
            throw ControlError.failed("The desktop setting could not be saved")
        }
        guard !isOn, isHiddenByFinder() else { return }
        CFPreferencesSetAppValue(Self.createDesktop as CFString, nil, Self.finder as CFString)
        CFPreferencesAppSynchronize(Self.finder as CFString)
        // Finder reads this setting only when it starts.
        _ = try await ProcessLauncher.run("/usr/bin/killall", ["Finder"], environment: [:], timeout: 10)
    }

    private func isHiddenByFinder() -> Bool {
        CFPreferencesAppSynchronize(Self.finder as CFString)
        var exists: DarwinBoolean = false
        let shows = CFPreferencesGetAppBooleanValue(Self.createDesktop as CFString, Self.finder as CFString, &exists)
        return exists.boolValue && !shows
    }
}

/// Mutes the current output device.
public final class MuteControl: SystemControl {
    public init() {}

    public func isOn() throws -> Bool {
        let device = try outputDevice()
        return try muteAddresses(of: device).allSatisfy { address in
            var address = address
            var value: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            try check(AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value))
            return value != 0
        }
    }

    public func set(_ isOn: Bool) throws {
        let device = try outputDevice()
        for var address in try muteAddresses(of: device) {
            var value: UInt32 = isOn ? 1 : 0
            let size = UInt32(MemoryLayout<UInt32>.size)
            try check(AudioObjectSetPropertyData(device, &address, 0, nil, size, &value))
        }
    }

    private func outputDevice() throws -> AudioObjectID {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        try check(AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device))
        guard device != kAudioObjectUnknown else { throw ControlError.unsupported }
        return device
    }

    /// The device's main switch, or one per channel on devices without it.
    private func muteAddresses(of device: AudioObjectID) throws -> [AudioObjectPropertyAddress] {
        func settable(_ element: AudioObjectPropertyElement) -> AudioObjectPropertyAddress? {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput, mElement: element)
            var isSettable: DarwinBoolean = false
            guard AudioObjectHasProperty(device, &address),
                  AudioObjectIsPropertySettable(device, &address, &isSettable) == noErr,
                  isSettable.boolValue else { return nil }
            return address
        }
        if let main = settable(kAudioObjectPropertyElementMain) { return [main] }
        let channels = [1, 2].compactMap { settable($0) }
        guard !channels.isEmpty else { throw ControlError.unsupported }
        return channels
    }

    private func check(_ status: OSStatus) throws {
        guard status == noErr else { throw ControlError.failed("Core Audio error \(status)") }
    }
}

public final class LocalSystemActions: SystemActionRunning {
    public init() {}

    public func run(_ action: SystemAction) async throws {
        switch action {
        case .startScreenSaver:
            let engine = URL(filePath: "/System/Library/CoreServices/ScreenSaverEngine.app")
            _ = try await NSWorkspace.shared.openApplication(at: engine, configuration: .init())
        case .emptyTrash:
            try await AppleScriptRunner.run("tell application \"Finder\" to empty trash")
        }
    }
}
