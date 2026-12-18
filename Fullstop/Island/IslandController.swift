import ActivityKit
import AppIntents
import AppKit
import Darwin
import Observation

@available(macOS 27.3, *)
@Observable
final class IslandController {
    static let shared = IslandController()

    private(set) var isAllowed: Bool
    private(set) var isWaitingForFocus = false

    @ObservationIgnored private let authorization = ActivityAuthorizationInfo()
    @ObservationIgnored private var activityID: String?
    @ObservationIgnored private var shown: IslandState?
    @ObservationIgnored private var stable: ChargeStatus?
    @ObservationIgnored private var candidate: (status: ChargeStatus, since: Date)?
    @ObservationIgnored private var candidateTask: Task<Void, Never>?
    @ObservationIgnored private var choice: Choice?
    @ObservationIgnored private var quietUntil = Date.distantPast
    @ObservationIgnored private var isPanelVisible = false
    @ObservationIgnored private var wasPluggedIn = false
    @ObservationIgnored private var unpluggedSince = Date.distantPast
    @ObservationIgnored private var spotlightUntil: Date?
    @ObservationIgnored private var spotlightTask: Task<Void, Never>?
    @ObservationIgnored private var pendingAlert: AlertConfiguration?
    @ObservationIgnored private var dismissed = false
    @ObservationIgnored private var isStopped = false
    @ObservationIgnored private var queue: Task<Void, Never>?
    @ObservationIgnored private var needsVisibility = false
    @ObservationIgnored private var standIn: NSWindow?
    @ObservationIgnored private var standInTask: Task<Void, Never>?
    @ObservationIgnored private var observers = Array<any NSObjectProtocol>()

    private static let spotlight: TimeInterval = 8
    private static let settle: TimeInterval = 15
    private static let blip: TimeInterval = 3
    private static let alertDelay = Duration.seconds(2)
    private static let estimateTolerance: TimeInterval = 90
    private static let standInAttempts = 4
    private static let standInDelay = Duration.milliseconds(300)

    private init() {
        isAllowed = authorization.areActivitiesEnabled
    }

    private var prefs: Preferences { Preferences.shared }
    private var charge: ChargeController { ChargeController.shared }

    var preview: IslandState {
        content(status: charge.status, battery: BatteryMonitor.shared.state, now: .now)
    }

    func start() {
        guard !DemoData.isEnabled else { return }
        IslandActions.perform = Self.perform
        Self.endStaleExtensions()
        for leftover in Activity<ChargeActivityAttributes>.activities.map(\.id) {
            enqueue { await Self.activity(leftover)?.end(nil, dismissalPolicy: .immediate) }
        }
        Task { [weak self] in
            guard let updates = self?.authorization.activityEnablementUpdates else { return }
            for await enabled in updates where self?.isAllowed != enabled {
                self?.isAllowed = enabled
            }
        }
        wasPluggedIn = BatteryMonitor.shared.state.isPluggedIn
        observers.append(
            NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { Self.shared.retry() }
            })
        trackChanges { [weak self] in
            self?.sync()
        }
    }

    func show() {
        dismissed = false
        highlight(.now)
        sync()
    }

    func retry() {
        if needsVisibility { sync() }
    }

    func setPanelVisible(_ visible: Bool) {
        isPanelVisible = visible
        if visible {
            spotlightUntil = nil
            pendingAlert = nil
        } else {
            quietUntil = max(quietUntil, .now.addingTimeInterval(Self.settle))
        }
        sync()
    }

    func stop() async {
        isStopped = true
        spotlightTask?.cancel()
        candidateTask?.cancel()
        hideStandIn()
        end()
        await queue?.value
    }

    private func sync() {
        let battery = BatteryMonitor.shared.state
        let status = charge.status
        let now = Date.now
        noteTransitions(to: status, battery: battery, now: now)
        guard !isStopped, prefs.islandEnabled, isAllowed, !dismissed, !isPanelVisible,
            wantsActivity(pluggedIn: battery.isPluggedIn, now: now)
        else {
            settleVisibility()
            end()
            return
        }
        let state = content(status: status, battery: battery, now: now)
        if activityID == nil {
            begin(state)
        } else {
            update(state)
        }
    }

    private func noteTransitions(to next: ChargeStatus, battery: BatteryState, now: Date) {
        let pluggedIn = battery.isPluggedIn
        let current = Choice(
            limit: prefs.chargeLimit, rest: prefs.restEnabled ? prefs.restDepth : nil, chargingToFull: charge.isChargingToFull)
        if wasPluggedIn != pluggedIn || current != choice {
            quietUntil = now.addingTimeInterval(Self.settle)
        }
        if wasPluggedIn != pluggedIn {
            dismissed = false
            if !pluggedIn {
                unpluggedSince = now
            } else if now.timeIntervalSince(unpluggedSince) >= Self.blip {
                highlight(now)
            }
        }
        wasPluggedIn = pluggedIn
        choice = current
        guard pluggedIn, let stable else {
            stable = pluggedIn ? next : nil
            candidate = nil
            return
        }
        if Self.isSameKind(stable, next) {
            self.stable = next
            candidate = nil
            return
        }
        if Self.isPause(from: stable, to: next, percent: battery.percent) {
            candidate = nil
            return
        }
        guard let candidate, Self.isSameKind(candidate.status, next) else {
            candidate = (next, now)
            confirm()
            return
        }
        guard now.timeIntervalSince(candidate.since) >= Self.settle else { return }
        self.stable = next
        self.candidate = nil
        guard candidate.since >= quietUntil, !isPanelVisible else { return }
        let alert = Self.alert(from: stable, to: next)
        guard alert != nil || Self.isMoment(from: stable, to: next) else { return }
        highlight(now)
        if let alert, prefs.islandAlerts.contains(alert) { pendingAlert = configuration(for: alert) }
    }

    private func confirm() {
        candidateTask?.cancel()
        candidateTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.settle + 0.25))
            guard !Task.isCancelled else { return }
            self?.sync()
        }
    }

    private func wantsActivity(pluggedIn: Bool, now: Date) -> Bool {
        if let spotlightUntil, now < spotlightUntil { return true }
        return prefs.islandAlwaysVisible && pluggedIn
    }

    private static func alert(from previous: ChargeStatus, to next: ChargeStatus) -> IslandAlert? {
        switch (previous, next) {
        case (.charging, .holding), (.charging, .full), (.charging, .resting), (.charging, .notCharging): .limitReached
        case (_, .heatPaused): .heatPaused
        case (_, .calibrating): .calibrating
        default: nil
        }
    }

    private static func isMoment(from previous: ChargeStatus, to next: ChargeStatus) -> Bool {
        switch (previous, next) {
        case (.draining, .holding), (.draining, .resting), (.resting, .charging), (.heatPaused, .charging): true
        default: false
        }
    }

    private static func isPause(from previous: ChargeStatus, to next: ChargeStatus, percent: Int) -> Bool {
        switch (previous, next) {
        case (.charging(let target), .holding), (.charging(let target), .notCharging): percent < target
        default: false
        }
    }

    private static func isSameKind(_ first: ChargeStatus, _ second: ChargeStatus) -> Bool {
        switch (first, second) {
        case (.charging, .charging), (.holding, .holding), (.resting, .resting), (.draining, .draining),
            (.usingBattery, .usingBattery):
            true
        default: first == second
        }
    }

    private func highlight(_ now: Date) {
        spotlightUntil = now.addingTimeInterval(Self.spotlight)
        spotlightTask?.cancel()
        spotlightTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.spotlight + 0.25))
            guard !Task.isCancelled else { return }
            self?.sync()
        }
    }

    private func content(status: ChargeStatus, battery: BatteryState, now: Date) -> IslandState {
        let target = status.target
        var end = charge.minutesRemaining.flatMap { minutes in
            target == nil || minutes <= 0 ? nil : now.addingTimeInterval(Double(minutes) * 60)
        }
        if let previous = shown?.end, let next = end, previous > now, abs(previous.timeIntervalSince(next)) < Self.estimateTolerance {
            end = previous
        }
        return IslandState(
            percent: battery.percent,
            limit: charge.displayLimit,
            floor: charge.restFloor,
            glyph: GlyphSpec.current(percent: battery.percent, status: status),
            title: status.text,
            detail: charge.note,
            target: target,
            end: end,
            watts: (battery.batteryPower * 2).rounded() / 2,
            value: prefs.islandValue,
            actions: prefs.islandControls ? actions(for: battery) : []
        )
    }

    private func actions(for battery: BatteryState) -> Array<IslandAction> {
        if charge.isChargingToFull || charge.isUsingBattery { return [.stop] }
        var actions = Array<IslandAction>()
        if prefs.chargeLimit < Preferences.limitRange.upperBound, battery.isPluggedIn, battery.percent < 100, !charge.isCalibrating {
            actions.append(.chargeToFull)
        }
        if charge.canUseBattery { actions.append(.useBattery) }
        return actions
    }

    private func begin(_ state: IslandState) {
        do {
            let activity = try Activity.request(
                attributes: ChargeActivityAttributes(), content: ActivityContent(state: state, staleDate: nil), pushType: nil)
            activityID = activity.id
            shown = state
            settleVisibility()
            watch(activity)
            if let alert = pendingAlert {
                pendingAlert = nil
                let id = activity.id
                enqueue {
                    try? await Task.sleep(for: Self.alertDelay)
                    await Self.activity(id)?.update(ActivityContent(state: state, staleDate: nil), alertConfiguration: alert)
                }
            }
        } catch {
            switch error as? ActivityAuthorizationError {
            case .visibility:
                needsVisibility = true
                showStandIn()
            case .denied:
                pendingAlert = nil
                if isAllowed { isAllowed = false }
            default: pendingAlert = nil
            }
        }
    }

    private func update(_ state: IslandState) {
        guard let activityID else { return }
        let alert = pendingAlert
        pendingAlert = nil
        guard state != shown || alert != nil else { return }
        shown = state
        enqueue { await Self.activity(activityID)?.update(ActivityContent(state: state, staleDate: nil), alertConfiguration: alert) }
    }

    private func end() {
        pendingAlert = nil
        guard let activityID else { return }
        self.activityID = nil
        shown = nil
        enqueue { await Self.activity(activityID)?.end(nil, dismissalPolicy: .immediate) }
    }

    private func watch(_ activity: Activity<ChargeActivityAttributes>) {
        Task { [weak self] in
            for await state in activity.activityStateUpdates where state == .dismissed || state == .ended {
                guard let self, activityID == activity.id else { return }
                activityID = nil
                shown = nil
                if state == .dismissed { dismissed = true } else { sync() }
                return
            }
        }
    }

    private func showStandIn() {
        guard standInTask == nil else { return }
        let window = standIn ?? Self.makeStandIn()
        standIn = window
        window.orderFrontRegardless()
        standInTask = Task { [weak self] in
            for _ in 0..<Self.standInAttempts {
                try? await Task.sleep(for: Self.standInDelay)
                guard let self, !Task.isCancelled, needsVisibility else { break }
                sync()
            }
            guard let self, !Task.isCancelled else { return }
            standInTask = nil
            standIn?.orderOut(nil)
            guard needsVisibility else { return }
            pendingAlert = nil
            if !isWaitingForFocus { isWaitingForFocus = true }
        }
    }

    private func hideStandIn() {
        standInTask?.cancel()
        standInTask = nil
        standIn?.orderOut(nil)
    }

    private func settleVisibility() {
        needsVisibility = false
        hideStandIn()
        if isWaitingForFocus { isWaitingForFocus = false }
    }

    private static func makeStandIn() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1, height: 1), styleMask: .borderless, backing: .buffered, defer: true)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        return window
    }

    private static func endStaleExtensions() {
        guard let current = processInfo(getpid()) else { return }
        let capacity = Int(proc_listallpids(nil, 0)) + 32
        var pids = Array<pid_t>(repeating: 0, count: capacity)
        let count = Int(proc_listallpids(&pids, Int32(capacity * MemoryLayout<pid_t>.stride)))
        for pid in pids.prefix(max(count, 0)) {
            guard let info = processInfo(pid), info.pbi_uid == current.pbi_uid,
                withUnsafeBytes(of: info.pbi_name, { String(bytes: $0.prefix { $0 != 0 }, encoding: .utf8) }) == "FullstopIsland",
                (info.pbi_start_tvsec, info.pbi_start_tvusec) < (current.pbi_start_tvsec, current.pbi_start_tvusec)
            else { continue }
            kill(pid, SIGTERM)
        }
    }

    private static func processInfo(_ pid: pid_t) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.stride)
        return proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size ? info : nil
    }

    nonisolated private static func activity(_ id: String) -> Activity<ChargeActivityAttributes>? {
        Activity<ChargeActivityAttributes>.activities.first { $0.id == id }
    }

    private func enqueue(_ work: @escaping @MainActor () async -> Void) {
        let previous = queue
        queue = Task {
            await previous?.value
            await work()
        }
    }

    private func configuration(for alert: IslandAlert) -> AlertConfiguration {
        let text: (title: String, body: String) =
            switch alert {
            case .limitReached: (L.reachedLimitTitle(BatteryMonitor.shared.state.percent.percentText), L.reachedLimitBody)
            case .heatPaused: (L.heatTitle, L.heatBody)
            case .calibrating: (L.calibrationTitle, L.calibrationBody)
            }
        return AlertConfiguration(
            title: LocalizedStringResource(stringLiteral: text.title), body: LocalizedStringResource(stringLiteral: text.body),
            sound: .named("Silence.caf"))
    }
}

@available(macOS 27.3, *)
extension IslandController {
    private struct Choice: Equatable {
        let limit: Int
        let rest: Int?
        let chargingToFull: Bool
    }

    private static func perform(_ action: IslandAction) {
        let charge = ChargeController.shared
        switch action {
        case .chargeToFull: charge.setChargingToFull(true)
        case .useBattery: charge.setUsingBattery(true)
        case .stop:
            if charge.isUsingBattery { charge.setUsingBattery(false) }
            if charge.isChargingToFull { charge.setChargingToFull(false) }
        }
    }
}

@available(macOS 27.3, *)
struct ShowChargingIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Show Charging"
    static let description: IntentDescription? = IntentDescription("Shows the charge and your limit as a Live Activity.")

    @MainActor func perform() -> some IntentResult {
        IslandController.shared.show()
        return .result()
    }
}
