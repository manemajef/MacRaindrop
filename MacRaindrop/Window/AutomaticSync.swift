import AppKit
import SwiftUI

extension View {
    /// Loads the library when a window opens and triggers a throttled refresh when switching
    /// sidebar locations. Ongoing background polling lives on `AppSession` (`SyncScheduler`)
    /// so syncing continues even when all windows are closed.
    func syncsAutomatically(location: SidebarItem?) -> some View {
        modifier(AutomaticSync(location: location))
    }
}

private struct AutomaticSync: ViewModifier {
    @Environment(LibraryStore.self) private var store
    let location: SidebarItem?

    func body(content: Content) -> some View {
        content
            .task {
                if store.phase == .idle {
                    await store.load()
                } else {
                    await store.syncIfStale(olderThan: SyncScheduler.Policy.activationStaleness)
                }
            }
            .onChange(of: location) { _, _ in
                Task {
                    await store.syncIfStale(olderThan: SyncScheduler.Policy.navigationStaleness)
                }
            }
    }
}

/// App-lifetime sync scheduler owned by `AppSession`.
///
/// Keeps the library fresh both when a window is open (even unfocused) and when the app is
/// running windowless in `.accessory` mode, while staying gentle on battery and API quota:
/// - Timer tolerance lets macOS coalesce wakeups instead of waking the CPU independently.
/// - Slows down when windowless (5m → 10m backoff) and in Low Power Mode.
/// - Pauses completely while the Mac is asleep, and refreshes shortly after wake.
@MainActor
final class SyncScheduler {
    enum Policy {
        /// Poll cadence while any app window is visible on screen (even unfocused).
        static let visibleInterval: Duration = .seconds(2 * 60)
        static let visibleTolerance: Duration = .seconds(20)
        /// Poll cadence while windowless or minimized, before idle backoff kicks in.
        static let backgroundInterval: Duration = .seconds(5 * 60)
        static let backgroundTolerance: Duration = .seconds(60)
        /// Slower cadence after repeated unchanged background checks.
        static let idleBackgroundInterval: Duration = .seconds(10 * 60)
        static let idleBackgroundTolerance: Duration = .seconds(90)
        /// Consecutive unchanged background polls before stepping from 5m to 10m.
        static let idleBackoffThreshold = 2
        /// Reduced cadences while macOS Low Power Mode is enabled.
        static let lowPowerVisibleInterval: Duration = .seconds(4 * 60)
        static let lowPowerVisibleTolerance: Duration = .seconds(45)
        static let lowPowerBackgroundInterval: Duration = .seconds(15 * 60)
        static let lowPowerBackgroundTolerance: Duration = .seconds(120)
        /// Cooldown for app activation, window focus/open, wake, and Quick Search.
        static let activationStaleness: Duration = .seconds(15)
        /// Cooldown for sidebar switches in an already-open window.
        static let navigationStaleness: Duration = .seconds(30)
        /// Short pause after system wake so Wi-Fi has a moment to reassociate.
        static let wakeDelay: Duration = .seconds(2)
    }

    private struct PollSchedule: Equatable {
        let interval: Duration
        let tolerance: Duration
        let isBackground: Bool
    }

    private var store: LibraryStore?
    private var pollTask: Task<Void, Never>?
    private var wakeTask: Task<Void, Never>?
    private var currentSchedule: PollSchedule?
    private var defaultObservers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var isSystemAsleep = false
    private var unchangedBackgroundPolls = 0

    private static var isRunningForPreviews: Bool {
        ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }

    func attach(to store: LibraryStore?) {
        stop()
        self.store = store
        guard store != nil, !Self.isRunningForPreviews else { return }
        installObservers()
        reschedulePollLoop()
    }

    /// Resets background backoff when the user interacts with the app (e.g. Quick Search),
    /// and resumes polling if a `didWake` notification was ever missed.
    func noteActivity() {
        let wasAsleep = isSystemAsleep
        isSystemAsleep = false
        unchangedBackgroundPolls = 0
        if wasAsleep { reschedulePollLoop() }
    }

    private func stop() {
        pollTask?.cancel()
        pollTask = nil
        currentSchedule = nil
        wakeTask?.cancel()
        wakeTask = nil

        let center = NotificationCenter.default
        for observer in defaultObservers { center.removeObserver(observer) }
        defaultObservers.removeAll()

        let workspaceCenter = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers { workspaceCenter.removeObserver(observer) }
        workspaceObservers.removeAll()

        isSystemAsleep = false
        unchangedBackgroundPolls = 0
    }

    private func installObservers() {
        let center = NotificationCenter.default

        defaultObservers.append(center.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.handleForegroundTrigger() }
        })

        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didDeminiaturizeNotification] {
            defaultObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let isPanel = note.object is NSPanel
                guard !isPanel else { return }
                Task { @MainActor [weak self] in self?.handleForegroundTrigger() }
            })
        }

        for name in [NSWindow.willCloseNotification, NSWindow.didMiniaturizeNotification] {
            defaultObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let isPanel = note.object is NSPanel
                guard !isPanel else { return }
                // Wait a turn so `willClose` finishes and `hasVisibleWindow` reflects the new state.
                Task { @MainActor [weak self] in self?.reschedulePollLoop() }
            })
        }

        defaultObservers.append(center.addObserver(
            forName: .NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.reschedulePollLoop() }
        })

        let workspaceCenter = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(workspaceCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.handleWillSleep() }
        })

        workspaceObservers.append(workspaceCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.handleDidWake() }
        })
    }

    private func handleForegroundTrigger() {
        guard let store else { return }
        // The user is interacting, so the Mac is awake even if `didWake` never arrived
        // (e.g. a sleep that was cancelled after `willSleep`). Otherwise polling stays off.
        isSystemAsleep = false
        unchangedBackgroundPolls = 0
        reschedulePollLoop()
        Task {
            if store.phase == .idle {
                await store.load()
            } else {
                await store.syncIfStale(olderThan: Policy.activationStaleness)
            }
        }
    }

    private func handleWillSleep() {
        isSystemAsleep = true
        pollTask?.cancel()
        pollTask = nil
        currentSchedule = nil
        wakeTask?.cancel()
        wakeTask = nil
    }

    private func handleDidWake() {
        isSystemAsleep = false
        unchangedBackgroundPolls = 0
        reschedulePollLoop()
        wakeTask?.cancel()
        wakeTask = Task { [weak self] in
            try? await Task.sleep(for: Policy.wakeDelay)
            guard !Task.isCancelled, let self, let store = self.store, !self.isSystemAsleep else { return }
            if store.phase == .idle {
                await store.load()
            } else {
                await store.syncIfStale(olderThan: Policy.activationStaleness)
            }
        }
    }

    private func reschedulePollLoop() {
        guard store != nil, !isSystemAsleep else {
            pollTask?.cancel()
            pollTask = nil
            currentSchedule = nil
            return
        }
        let desired = nextPollSchedule()
        if pollTask != nil, currentSchedule == desired { return }

        pollTask?.cancel()
        currentSchedule = desired
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let schedule = self.nextPollSchedule()
                self.currentSchedule = schedule
                do {
                    try await Task.sleep(for: schedule.interval, tolerance: schedule.tolerance)
                } catch {
                    return
                }
                guard !Task.isCancelled, !self.isSystemAsleep, let store = self.store else { return }
                let revisionBefore = store.revision
                if store.phase == .idle {
                    await store.load()
                } else {
                    await store.syncIfStale(olderThan: Policy.activationStaleness)
                }
                if schedule.isBackground {
                    if store.revision != revisionBefore {
                        self.unchangedBackgroundPolls = 0
                    } else {
                        self.unchangedBackgroundPolls += 1
                    }
                } else {
                    self.unchangedBackgroundPolls = 0
                }
            }
        }
    }

    private func nextPollSchedule() -> PollSchedule {
        let visible = AppDelegate.hasVisibleWindow
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        if visible {
            return lowPower
                ? PollSchedule(interval: Policy.lowPowerVisibleInterval, tolerance: Policy.lowPowerVisibleTolerance, isBackground: false)
                : PollSchedule(interval: Policy.visibleInterval, tolerance: Policy.visibleTolerance, isBackground: false)
        }
        if lowPower {
            return PollSchedule(interval: Policy.lowPowerBackgroundInterval, tolerance: Policy.lowPowerBackgroundTolerance, isBackground: true)
        }
        if unchangedBackgroundPolls >= Policy.idleBackoffThreshold {
            return PollSchedule(interval: Policy.idleBackgroundInterval, tolerance: Policy.idleBackgroundTolerance, isBackground: true)
        }
        return PollSchedule(interval: Policy.backgroundInterval, tolerance: Policy.backgroundTolerance, isBackground: true)
    }
}
