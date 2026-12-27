import SwiftUI
import TamarindApp

/// Covers every screen while the input is locked.
@MainActor
final class LockOverlay {
    private let controls: ControlPanel
    private var windows: [NSWindow] = []

    init(controls: ControlPanel) {
        self.controls = controls
        observe()
    }

    private func observe() {
        withObservationTracking {
            _ = controls.isInputLocked
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.update()
                self?.observe()
            }
        }
    }

    private func update() {
        windows.forEach { $0.close() }
        windows = controls.isInputLocked ? NSScreen.screens.map(makeWindow) : []
    }

    private func makeWindow(on screen: NSScreen) -> NSWindow {
        let window = NSWindow(
            contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.contentView = NSHostingView(rootView: LockView(controls: controls))
        window.setFrame(screen.frame, display: true)
        window.orderFrontRegardless()
        return window
    }
}

struct LockView: View {
    let controls: ControlPanel

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            HoldRing(controls: controls)
            Text("Keyboard and trackpad are locked")
                .font(.system(size: 30, weight: .semibold))
                .padding(.top, 36)
            Text("You can wipe your Mac now.")
                .font(.title3)
                .foregroundStyle(.secondary)
                .padding(.top, 8)
            Spacer()
            VStack(spacing: 16) {
                HStack(spacing: 12) {
                    Keycap(symbol: "control", name: "control", isPressed: controls.isHoldingExitKeys)
                    Text(verbatim: "+").font(.title3).foregroundStyle(.tertiary)
                    Keycap(symbol: "escape", name: "esc", isPressed: controls.isHoldingExitKeys)
                }
                .accessibilityHidden(true)
                Text(controls.isHoldingExitKeys ? "Keep holding…" : "Hold Control + Esc for 3 seconds to unlock")
                    .font(.headline)
                if let end = controls.inputLockEnd {
                    Text("Unlocks by itself in \(Text(timerInterval: Date.now...max(.now, end)))")
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.bottom, 72)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            // Nearly black, so that dust and smudges stand out while wiping.
            RadialGradient(
                colors: [Color(white: 0.11), .black], center: .center, startRadius: 0, endRadius: 700)
        }
        .environment(\.colorScheme, .dark)
    }
}

/// Fills up while the exit keys are held.
private struct HoldRing: View {
    let controls: ControlPanel

    var body: some View {
        TimelineView(.animation(paused: !controls.isHoldingExitKeys)) { context in
            ZStack {
                Circle().stroke(.white.opacity(0.1), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: controls.exitHoldProgress(at: context.date))
                    .stroke(.orange, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: "lock.fill")
                    .font(.system(size: 44, weight: .medium))
                    .foregroundStyle(controls.isHoldingExitKeys ? .orange : .white)
            }
        }
        .frame(width: 132, height: 132)
        .accessibilityHidden(true)
    }
}

private struct Keycap: View {
    let symbol: String
    let name: String
    let isPressed: Bool

    var body: some View {
        VStack(alignment: .leading) {
            Image(systemName: symbol).font(.system(size: 15, weight: .medium))
            Spacer()
            Text(verbatim: name).font(.system(size: 13))
        }
        .padding(10)
        .frame(width: 84, height: 64, alignment: .leading)
        .foregroundStyle(isPressed ? .orange : .white)
        .background(.white.opacity(isPressed ? 0.05 : 0.1), in: .rect(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10).strokeBorder(isPressed ? .orange : .white.opacity(0.18))
        }
    }
}
