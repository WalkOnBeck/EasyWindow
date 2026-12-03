import AppKit
import ApplicationServices
import Combine
import ServiceManagement

@MainActor
final class AppModel: ObservableObject {
    private let store = SettingsStore()
    private let accessibility = AXWindowService()
    private let layoutEngine = LayoutEngine()
    private let shortcuts = ShortcutService()
    private var refreshTask: Task<Void, Never>?
    private var toolbarGeometryTask: Task<Void, Never>?
    private var pointerDownMonitor: Any?
    private var pointerDraggedMonitor: Any?
    private var pointerUpMonitor: Any?
    private var activeWindowDrag: ActiveWindowDrag?
    private var activeResizeDisplayID: String?
    private var pendingCancelledPointerUp = false
    private var previewMainRatios: [String: Double] = [:]
    private var hasStarted = false
    private var orderedWindowIDs: [String: [WindowIdentity]] = [:]
    private var floatingWindowIDs: Set<WindowIdentity> = []
    private var stackActiveIndices: [String: [Int: Int]] = [:]
    private var stackRaisedMembers: [String: [Int: WindowIdentity]] = [:]
    private lazy var windowToolbar = WindowToolbarController(
        onAction: { [weak self] action in self?.performToolbarAction(action) },
        onDrag: { [weak self] phase, point in self?.handleToolbarDrag(phase, at: point) }
    )
    private lazy var swapHighlight = SwapHighlightController()
    private lazy var modeOverlay = WorkspaceModeOverlayController()
    private lazy var tabView = TabViewWindowController()
    private var modeSnapshot: WorkspaceModeSnapshot?
    private var escapeGlobalMonitor: Any?
    private var escapeLocalMonitor: Any?

    @Published private(set) var isPaused: Bool
    @Published private(set) var hasCompletedOnboarding: Bool
    @Published private(set) var hasPresentedWelcome = false
    @Published private(set) var launchAtLogin: Bool
    @Published private(set) var isAuthorized = false
    @Published private(set) var windows: [ManagedWindow] = []
    @Published private(set) var displayIDs: [String] = []
    @Published private(set) var lastError: String?
    @Published private(set) var settingsRevision = 0
    @Published private(set) var shortcutPreferences: ShortcutPreferences
    @Published private(set) var hasShortcutConflict = false
    @Published private(set) var onboardingReplayRequested = false
    @Published private(set) var workspaceMode: WorkspaceMode = .none
    @Published private(set) var isTabViewPresented = false
    @Published private(set) var setups: [SetupDefinition] = []
    @Published private(set) var activeSetupID: UUID?
    @Published private(set) var appearance: AppearancePreferences
    @Published private(set) var entitlementStatus: EntitlementStatus = .needsActivation
    @Published var selectedDisplayID: String?
    private let licenseKeyStore = InMemoryLicenseKeyStore()
    private var applicationsHiddenBySetup: [String] = []

    var focusedBundleIdentifier: String? { windows.first(where: \.isFocused)?.bundleIdentifier }

    var focusedWindowIdentity: WindowIdentity? { windows.first(where: \.isFocused)?.identity }

    var allDisplayProfiles: [String: DisplayProfile] {
        _ = settingsRevision
        return store.settings.profiles
    }

    init() {
        isPaused = store.settings.isPaused
        hasCompletedOnboarding = store.settings.hasCompletedOnboarding
        launchAtLogin = SMAppService.mainApp.status == .enabled
        shortcutPreferences = store.settings.shortcuts
        setups = store.settings.setups
        appearance = store.settings.appearance
        refreshEntitlementStatus()
    }

    func refreshEntitlementStatus() {
        let remaining = LicensePlanner.trialDaysRemaining(
            now: Date(),
            installedAt: licenseKeyStore.installationDate
        )
        entitlementStatus = LicensePlanner.status(
            hasActivation: licenseKeyStore.storedKeyReference != nil,
            trialDaysRemaining: remaining
        )
    }

    /// Local-only key reference storage. A production activation service must
    /// perform real verification before calling this; no verification happens here.
    func storeLocalLicenseReference(_ reference: String) {
        licenseKeyStore.saveKeyReference(reference)
        refreshEntitlementStatus()
    }

    func clearLocalLicenseReference() {
        licenseKeyStore.clearKeyReference()
        refreshEntitlementStatus()
    }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        isAuthorized = accessibility.isAuthorized
        accessibility.onChange = { [weak self] in self?.scheduleRefresh() }
        accessibility.onGeometryChange = { [weak self] in self?.scheduleToolbarGeometryRefresh() }
        modeOverlay.onRequestExit = { [weak self] in self?.exitWorkspaceMode() }
        applyAppearance()
        shortcuts.onAction = { [weak self] action in self?.handle(action) }
        shortcuts.onRegistrationFailure = { [weak self] _ in
            self?.hasShortcutConflict = true
            self?.lastError = "快捷键已被其他应用占用，可从菜单栏使用对应操作。"
        }
        shortcuts.configure(enabled: shortcutPreferences.enabled && hasCompletedOnboarding, modifier: shortcutPreferences.modifier)
        registerPointerMonitors()
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.scheduleRefresh() }
        }
        let workspaceNotifications = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification, NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            workspaceNotifications.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.scheduleRefresh() }
            }
        }
        displayIDs = DisplayDescriptor.current().map(\.id)
        selectedDisplayID = displayIDs.first
        if isAuthorized {
            refreshNow()
        } else {
            windowToolbar.hide()
        }
    }

    func requestAccessibilityPermission() {
        accessibility.requestAuthorizationPrompt()
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            self?.refreshAuthorizationStatus()
        }
    }

    @discardableResult
    func refreshAuthorizationStatus() -> Bool {
        isAuthorized = accessibility.isAuthorized
        if isAuthorized { scheduleRefresh() }
        return isAuthorized
    }

    func togglePaused() {
        isPaused.toggle()
        store.setPaused(isPaused)
        settingsRevision += 1
        if isPaused {
            exitWorkspaceMode()
            dismissTabView()
            deactivateSetup()
            activeWindowDrag = nil
            activeResizeDisplayID = nil
            previewMainRatios.removeAll()
            swapHighlight.hide()
        } else {
            scheduleRefresh()
        }
        updateWindowToolbar()
    }

    func startManaging() {
        guard isAuthorized else {
            requestAccessibilityPermission()
            return
        }
        hasCompletedOnboarding = true
        isPaused = false
        store.completeOnboarding()
        store.setPaused(false)
        settingsRevision += 1
        hasShortcutConflict = false
        shortcuts.configure(enabled: shortcutPreferences.enabled, modifier: shortcutPreferences.modifier)
        scheduleRefresh()
    }

    func markWelcomePresented() { hasPresentedWelcome = true }

    func replayOnboarding() {
        onboardingReplayRequested = true
        markWelcomePresented()
    }

    func clearReplayRequest() { onboardingReplayRequested = false }

    func recheckShortcuts() {
        lastError = nil
        hasShortcutConflict = false
        shortcuts.configure(enabled: shortcutPreferences.enabled && hasCompletedOnboarding, modifier: shortcutPreferences.modifier)
    }

    func setLayout(_ kind: LayoutKind, for displayID: String) {
        var profile = store.profile(for: displayID)
        profile.layout = kind
        store.updateProfile(profile, for: displayID)
        settingsRevision += 1
        scheduleRefresh()
    }

    func setTileLimit(_ count: Int, for displayID: String) {
        var profile = store.profile(for: displayID)
        profile.tileLimit = min(maximumTileCount(for: displayID), max(1, count))
        store.updateProfile(profile, for: displayID)
        settingsRevision += 1
        scheduleRefresh()
    }

    func setMainRatio(_ ratio: MainWindowRatio, for displayID: String) {
        var profile = store.profile(for: displayID)
        profile.mainRatio = ratio.rawValue
        store.updateProfile(profile, for: displayID)
        settingsRevision += 1
        scheduleRefresh()
    }

    func setShortcutsEnabled(_ enabled: Bool) {
        shortcutPreferences.enabled = enabled
        saveShortcutPreferences()
    }

    func setShortcutModifier(_ modifier: GlobalShortcutModifier) {
        shortcutPreferences.modifier = modifier
        saveShortcutPreferences()
    }

    private func saveShortcutPreferences() {
        store.setShortcuts(shortcutPreferences)
        settingsRevision += 1
        hasShortcutConflict = false
        shortcuts.configure(enabled: shortcutPreferences.enabled && hasCompletedOnboarding, modifier: shortcutPreferences.modifier)
        lastError = nil
    }

    func setMainRatioValue(_ ratio: Double, for displayID: String, persist: Bool = true) {
        var profile = store.profile(for: displayID)
        profile.mainRatio = min(0.75, max(0.4, ratio))
        if persist {
            store.updateProfile(profile, for: displayID)
            settingsRevision += 1
        }
        scheduleRefresh(delay: .milliseconds(24))
    }

    func setMainWindowEnabled(_ enabled: Bool, for displayID: String) {
        var profile = store.profile(for: displayID)
        profile.mainWindowEnabled = enabled
        store.updateProfile(profile, for: displayID)
        settingsRevision += 1
        scheduleRefresh()
    }

    func setGap(_ gap: Double, for displayID: String) {
        store.setGap(gap, for: displayID)
        settingsRevision += 1
        scheduleRefresh()
    }

    func setStacksEnabled(_ enabled: Bool, for displayID: String) {
        var current = store.profile(for: displayID)
        current.stacksEnabled = enabled
        store.updateProfile(current, for: displayID)
        settingsRevision += 1
        if !enabled { stackActiveIndices[displayID] = nil }
        scheduleRefresh()
    }

    func stacksEnabled(for displayID: String) -> Bool {
        _ = settingsRevision
        return store.profile(for: displayID).stacksEnabled
    }

    func resetWorkspacePreferences() {
        store.resetWorkspacePreferences()
        settingsRevision += 1
        scheduleRefresh()
    }

    func setTilingEnabled(_ enabled: Bool, for bundleIdentifier: String) {
        var rule = store.settings.appRules[bundleIdentifier] ?? AppRule(bundleIdentifier: bundleIdentifier)
        rule.tilingEnabled = enabled
        rule.alwaysFloating = !enabled
        store.updateAppRule(rule)
        settingsRevision += 1
        scheduleRefresh()
    }

    func isTilingEnabled(for bundleIdentifier: String) -> Bool {
        _ = settingsRevision
        let rule = store.settings.appRules[bundleIdentifier]
        return rule?.tilingEnabled != false && rule?.alwaysFloating != true
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            store.setLaunchAtLogin(enabled)
            launchAtLogin = enabled
            settingsRevision += 1
            lastError = nil
        } catch {
            lastError = "无法更新登录启动状态，请在系统设置的登录项中检查 EasyWindow。"
        }
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func profile(for displayID: String) -> DisplayProfile {
        _ = settingsRevision
        var profile = store.profile(for: displayID)
        if let preview = previewMainRatios[displayID] { profile.mainRatio = preview }
        return profile
    }

    private func currentStackAssignment(for displayID: String) -> StackAssignment? {
        guard windows.contains(where: { $0.displayID == displayID && $0.isFocused }) else { return nil }
        let order = orderedWindowIDs[displayID] ?? windows.filter { $0.displayID == displayID }.map(\.identity)
        let currentProfile = profile(for: displayID)
        return StackPlanner.assign(
            order: order,
            capacity: min(currentProfile.tileLimit, maximumTileCount(for: displayID)),
            enabled: currentProfile.stacksEnabled,
            activeIndices: stackActiveIndices[displayID] ?? [:]
        )
    }

    func maximumTileCount(for displayID: String) -> Int {
        guard let display = DisplayDescriptor.current().first(where: { $0.id == displayID }) else { return 4 }
        let profile = store.profile(for: displayID)
        return profile.layout == .side && display.workArea.width / max(1, display.workArea.height) >= 2 ? 5 : 4
    }

    func tiledBundleIdentifiers(for displayID: String) -> [String] {
        Array(Set(windows.filter { $0.displayID == displayID }.map(\.bundleIdentifier))).sorted()
    }

    func allKnownBundleIdentifiers() -> [String] {
        _ = settingsRevision
        return Set(windows.map(\.bundleIdentifier) + store.settings.appRules.keys).sorted()
    }

    func displayName(for displayID: String) -> String {
        guard let display = DisplayDescriptor.current().first(where: { $0.id == displayID }) else {
            return "已拔除显示器 · \(displayID.prefix(4))"
        }
        return display.screen.localizedName
    }

    private func registerPointerMonitors() {
        guard pointerDownMonitor == nil else { return }
        pointerDownMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            let point = NSEvent.mouseLocation
            Task { @MainActor in self?.beginPointerOperation(at: point) }
        }
        pointerDraggedMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged) { [weak self] _ in
            let point = NSEvent.mouseLocation
            Task { @MainActor in self?.updatePointerOperation(at: point) }
        }
        pointerUpMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in
            let point = NSEvent.mouseLocation
            Task { @MainActor in self?.finishPointerOperation(at: point) }
        }
        escapeGlobalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return }
            Task { @MainActor in self?.cancelPointerOperationIfActive() }
        }
        escapeLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                Task { @MainActor in self?.cancelPointerOperationIfActive() }
            }
            return event
        }
    }

    private func cancelPointerOperationIfActive() {
        if workspaceMode != .none {
            exitWorkspaceMode()
            return
        }
        guard activeWindowDrag != nil || activeResizeDisplayID != nil else { return }
        cancelPointerOperation()
    }

    func setWorkspaceMode(_ requested: WorkspaceMode) {
        guard isAuthorized, hasCompletedOnboarding, !isPaused else { return }
        if requested == .none {
            exitWorkspaceMode()
            return
        }
        let next = WorkspaceModePlanner.toggled(requested, from: workspaceMode)
        if next == .none {
            exitWorkspaceMode()
            return
        }
        if workspaceMode != .none { exitWorkspaceMode() }

        let displays = DisplayDescriptor.current()
        switch next {
        case .focus(let windowID):
            guard let focused = windows.first(where: { $0.identity == windowID }) else { return }
            modeSnapshot = WorkspaceModePlanner.capture(
                windows: windows.map { ($0.identity, $0.frame, $0.displayID) },
                order: orderedWindowIDs
            )
            let target = WorkspaceModePlanner.focusFrame(
                windowFrame: focused.frame,
                in: displays.first(where: { $0.id == focused.displayID })?.workArea ?? focused.frame
            )
            if !approximatelyEqual(focused.frame, target) {
                _ = accessibility.move(focused, to: target)
            }
            _ = accessibility.raise(focused)
            modeOverlay.showFocus(excluding: target, in: displays)
        case .noPeek:
            modeOverlay.showNoPeek(in: displays)
        case .cleanSpace:
            modeOverlay.showCleanSpace(in: displays)
        case .none:
            return
        }
        workspaceMode = next
        windowToolbar.hide()
        swapHighlight.hide()
    }

    func updateAppearance(_ preferences: AppearancePreferences) {
        store.updateAppearance(preferences)
        appearance = store.settings.appearance
        settingsRevision += 1
        applyAppearance()
    }

    private func applyAppearance() {
        NSApp.appearance = AppearancePlanner.appearance(for: appearance.mode)
        swapHighlight.updateAppearance(
            opacity: CGFloat(AppearancePlanner.boundedOpacity(appearance.highlightOpacity)),
            showBorder: appearance.showBorders
        )
    }

    func saveSetup(_ setup: SetupDefinition) {
        store.saveSetup(setup)
        setups = store.settings.setups
        settingsRevision += 1
    }

    func deleteSetup(id: UUID) {
        if activeSetupID == id { deactivateSetup() }
        store.deleteSetup(id: id)
        setups = store.settings.setups
        settingsRevision += 1
    }

    func activateSetup(id: UUID) {
        guard let setup = setups.first(where: { $0.id == id }) else { return }
        if activeSetupID != nil { deactivateSetup() }
        guard isAuthorized, hasCompletedOnboarding, !isPaused else { return }

        for (displayID, var profile) in setup.displayProfiles {
            profile.stacksEnabled = store.profile(for: displayID).stacksEnabled
            store.updateProfile(profile, for: displayID)
        }
        settingsRevision += 1

        let runningApps = NSWorkspace.shared.runningApplications
        let runningIDs = Set(runningApps.compactMap(\.bundleIdentifier))
        for bundleID in SetupPlanner.applicationsToLaunch(in: setup, running: runningIDs) {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { continue }
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
        }

        let included = Set(setup.bundleIdentifiers)
        let targets = SetupPlanner.hidingTargets(
            running: runningApps.compactMap { app in
                guard let bundleID = app.bundleIdentifier else { return nil }
                return (bundleID, app.processIdentifier)
            },
            included: included,
            ownPID: ProcessInfo.processInfo.processIdentifier
        )
        applicationsHiddenBySetup = targets
        for bundleID in targets {
            for app in runningApps where app.bundleIdentifier == bundleID { app.hide() }
        }

        activeSetupID = id
        scheduleRefresh(delay: .milliseconds(120))
    }

    func deactivateSetup() {
        guard activeSetupID != nil else { return }
        let runningApps = NSWorkspace.shared.runningApplications
        for bundleID in applicationsHiddenBySetup {
            for app in runningApps where app.bundleIdentifier == bundleID { app.unhide() }
        }
        applicationsHiddenBySetup = []
        activeSetupID = nil
        scheduleRefresh(delay: .milliseconds(60))
    }

    func setup(at digit: Int) -> SetupDefinition? {
        guard setups.indices.contains(digit) else { return nil }
        return setups[digit]
    }

    func presentTabView() {
        guard isAuthorized, hasCompletedOnboarding, !isPaused else { return }
        let snapshots = TabViewPlanner.snapshots(from: windows)
        guard !snapshots.isEmpty else { return }
        tabView.show(
            windows: snapshots,
            initialSelection: TabViewPlanner.initialSelection(snapshots),
            onSelect: { [weak self] identity in
                Task { @MainActor in self?.activateWindow(identity) }
            },
            onCancel: { [weak self] in
                Task { @MainActor in self?.isTabViewPresented = false }
            }
        )
        isTabViewPresented = true
    }

    func dismissTabView() {
        tabView.close()
        isTabViewPresented = false
    }

    private func activateWindow(_ identity: WindowIdentity) {
        isTabViewPresented = false
        guard let window = windows.first(where: { $0.identity == identity }) else { return }
        _ = accessibility.activate(window)
    }

    func exitWorkspaceMode() {
        guard workspaceMode != .none else { return }
        modeOverlay.hide()
        if let snapshot = modeSnapshot {
            let byIdentity = Dictionary(uniqueKeysWithValues: windows.map { ($0.identity, $0) })
            let present = Set(byIdentity.keys)
            for (identity, frame) in WorkspaceModePlanner.restoredFrames(snapshot, present: present) {
                guard let window = byIdentity[identity], !approximatelyEqual(window.frame, frame) else { continue }
                _ = accessibility.move(window, to: frame)
            }
            for (displayID, order) in snapshot.order {
                orderedWindowIDs[displayID] = order.filter { present.contains($0) }
            }
            modeSnapshot = nil
        }
        workspaceMode = .none
        scheduleRefresh(delay: .milliseconds(24))
        scheduleToolbarGeometryRefresh()
    }

    private func beginPointerOperation(at point: CGPoint) {
        guard !isPaused, activeWindowDrag == nil, activeResizeDisplayID == nil else { return }
        if let displayID = displayNearMainDivider(at: point) {
            activeResizeDisplayID = displayID
            previewMainRatios[displayID] = profile(for: displayID).mainRatio
            return
        }
        let hitWindows = windows.filter { $0.frame.contains(point) }.sorted { $0.isFocused && !$1.isFocused }
        guard let window = hitWindows.first, window.isMovable, point.y >= window.frame.maxY - 48 else { return }
        activeWindowDrag = ActiveWindowDrag(
            sourceID: window.identity,
            startPoint: point,
            initialFrame: window.frame,
            currentFrame: window.frame,
            initialWindows: windows,
            movesSourceWithPointer: false
        )
    }

    private func updatePointerOperation(at point: CGPoint) {
        if let displayID = activeResizeDisplayID,
           let display = DisplayDescriptor.current().first(where: { $0.id == displayID }) {
            swapHighlight.hide()
            let profile = profile(for: displayID)
            let portrait = usesPortraitMainSplit(profile: profile, area: display.workArea)
            let value: Double
            if portrait {
                value = Double((display.workArea.maxY - point.y) / max(1, display.workArea.height))
            } else {
                value = Double((point.x - display.workArea.minX) / max(1, display.workArea.width))
            }
            previewMainRatios[displayID] = min(0.75, max(0.4, value))
            scheduleRefresh(delay: .milliseconds(24))
            return
        }
        guard var drag = activeWindowDrag else { return }
        let distance = hypot(point.x - drag.startPoint.x, point.y - drag.startPoint.y)
        guard drag.isMoving || distance > 12 else { return }
        drag.isMoving = true
        drag.currentFrame = drag.initialFrame.offsetBy(
            dx: point.x - drag.startPoint.x,
            dy: point.y - drag.startPoint.y
        )
        activeWindowDrag = drag
        if drag.movesSourceWithPointer,
           let source = drag.initialWindows.first(where: { $0.identity == drag.sourceID }) {
            _ = accessibility.move(source, to: drag.currentFrame)
        }
        updateSwapHighlight(for: drag, at: point)
        updateWindowToolbar()
    }

    private func finishPointerOperation(at point: CGPoint) {
        swapHighlight.hide()
        if activeWindowDrag == nil && pendingCancelledPointerUp {
            pendingCancelledPointerUp = false
            scheduleRefresh(delay: .milliseconds(24))
            return
        }
        pendingCancelledPointerUp = false
        if let displayID = activeResizeDisplayID {
            let ratio = previewMainRatios.removeValue(forKey: displayID)
            activeResizeDisplayID = nil
            if let ratio { setMainRatioValue(ratio, for: displayID) }
            return
        }

        guard let drag = activeWindowDrag else { return }
        activeWindowDrag = nil
        guard drag.isMoving else { return }

        let current = accessibility.scan()
        windows = current
        displayIDs = DisplayDescriptor.current().map(\.id)
        reconcileWindowOrder(with: current)
        guard let moved = current.first(where: { $0.identity == drag.sourceID }),
              let destination = swapDestination(for: drag, draggedFrame: moved.frame, pointer: point),
              current.contains(where: { $0.identity == destination.identity }) else {
            applyLayouts()
            scheduleRefresh(delay: .milliseconds(60))
            return
        }
        var order = orderedWindowIDs[destination.displayID] ?? current.filter { $0.displayID == destination.displayID }.map(\.identity)
        if let sourceIndex = order.firstIndex(of: moved.identity),
           let destinationIndex = order.firstIndex(of: destination.identity) {
            order.swapAt(sourceIndex, destinationIndex)
            orderedWindowIDs[destination.displayID] = order
        }
        applyLayouts()
        scheduleRefresh(delay: .milliseconds(60))
    }

    private func updateSwapHighlight(for drag: ActiveWindowDrag, at point: CGPoint) {
        guard drag.isMoving,
              let destination = swapDestination(for: drag, draggedFrame: drag.currentFrame, pointer: point) else {
            swapHighlight.hide()
            return
        }
        swapHighlight.show(frame: destination.frame)
    }

    private func swapDestination(
        for drag: ActiveWindowDrag,
        draggedFrame: CGRect,
        pointer: CGPoint
    ) -> SwapWindowSnapshot? {
        guard let source = drag.initialWindows.first(where: { $0.identity == drag.sourceID }) else { return nil }
        let candidates = drag.initialWindows.map { window in
            SwapWindowSnapshot(
                identity: window.identity,
                displayID: window.displayID,
                frame: window.frame,
                isTilingEnabled: isTilingEnabled(for: window.bundleIdentifier)
                    && !floatingWindowIDs.contains(window.identity)
            )
        }
        return SwapTargetPlanner.destination(
            sourceID: drag.sourceID,
            sourceDisplayID: source.displayID,
            draggedFrame: draggedFrame,
            pointer: pointer,
            candidates: candidates
        )
    }

    private func displayNearMainDivider(at point: CGPoint) -> String? {
        for display in DisplayDescriptor.current() where display.workArea.insetBy(dx: -16, dy: -16).contains(point) {
            let profile = profile(for: display.id)
            guard (profile.layout == .side || profile.mainWindowEnabled),
                  windows.filter({ $0.displayID == display.id }).count > 1 else { continue }
            let portrait = usesPortraitMainSplit(profile: profile, area: display.workArea)
            if portrait {
                let y = display.workArea.maxY - display.workArea.height * profile.mainRatio
                if abs(point.y - y) <= 10 { return display.id }
            } else {
                let x = display.workArea.minX + display.workArea.width * profile.mainRatio
                if abs(point.x - x) <= 10 { return display.id }
            }
        }
        return nil
    }

    private func usesPortraitMainSplit(profile: DisplayProfile, area: CGRect) -> Bool {
        if profile.layout == .rows { return true }
        if profile.layout == .columns { return false }
        return area.height > area.width
    }

    private func handle(_ action: ShortcutAction) {
        switch action {
        case .togglePause: togglePaused()
        case .left: swapFocused(toward: .left)
        case .right: swapFocused(toward: .right)
        case .up: swapFocused(toward: .up)
        case .down: swapFocused(toward: .down)
        case .cycleStack: cycleStack()
        case .tabView: presentTabView()
        case .setup(let digit):
            guard let setup = setup(at: digit) else { return }
            if activeSetupID == setup.id { deactivateSetup() } else { activateSetup(id: setup.id) }
        }
    }

    func perform(_ action: ShortcutAction) { handle(action) }

    private func handleToolbarDrag(_ phase: WindowToolbarDragPhase, at point: CGPoint) {
        switch phase {
        case .began:
            guard !isPaused, activeWindowDrag == nil, activeResizeDisplayID == nil,
                  let window = windows.first(where: \.isFocused), window.isMovable else { return }
            activeWindowDrag = ActiveWindowDrag(
                sourceID: window.identity,
                startPoint: point,
                initialFrame: window.frame,
                currentFrame: window.frame,
                initialWindows: windows,
                movesSourceWithPointer: true
            )
        case .changed:
            updatePointerOperation(at: point)
        case .ended:
            finishPointerOperation(at: point)
        case .cancelled:
            cancelPointerOperation()
        }
    }

    private func performToolbarAction(_ action: WindowToolbarAction) {
        guard !isPaused, let source = windows.first(where: \.isFocused) else { return }
        switch action {
        case .swap:
            let eligible = windows.filter {
                $0.displayID == source.displayID
                    && isTilingEnabled(for: $0.bundleIdentifier)
                    && !floatingWindowIDs.contains($0.identity)
            }
            let order = orderedWindowIDs[source.displayID] ?? windows.filter { $0.displayID == source.displayID }.map(\.identity)
            var eligibleIDs = Set(eligible.map(\.identity))
            eligibleIDs.insert(source.identity)
            guard let updated = WindowOrderPlanner.swappingWithNext(
                order,
                source: source.identity,
                eligible: eligibleIDs
            ) else { return }
            floatingWindowIDs.remove(source.identity)
            orderedWindowIDs[source.displayID] = updated
        case .makeMain:
            let order = orderedWindowIDs[source.displayID] ?? windows.filter { $0.displayID == source.displayID }.map(\.identity)
            guard let updated = WindowOrderPlanner.makingMain(order, source: source.identity) else { return }
            orderedWindowIDs[source.displayID] = updated
            floatingWindowIDs.remove(source.identity)
            var displayProfile = store.profile(for: source.displayID)
            displayProfile.mainWindowEnabled = true
            store.updateProfile(displayProfile, for: source.displayID)
            settingsRevision += 1
        case .toggleFloating:
            if floatingWindowIDs.contains(source.identity) {
                floatingWindowIDs.remove(source.identity)
            } else if !isTilingEnabled(for: source.bundleIdentifier) {
                setTilingEnabled(true, for: source.bundleIdentifier)
            } else {
                floatingWindowIDs.insert(source.identity)
            }
        case .excludeApplication:
            setTilingEnabled(false, for: source.bundleIdentifier)
        case .cycleStack:
            cycleStack()
            return
        }
        applyLayouts()
        updateWindowToolbar()
        scheduleRefresh(delay: .milliseconds(60))
    }

    func cycleStack() {
        guard !isPaused, let focused = windows.first(where: \.isFocused) else { return }
        let displayID = focused.displayID
        let ordered = orderedWindowIDs[displayID] ?? windows.filter { $0.displayID == displayID }.map(\.identity)
        let currentProfile = profile(for: displayID)
        let capacity = min(currentProfile.tileLimit, maximumTileCount(for: displayID))
        let assignment = StackPlanner.assign(
            order: ordered,
            capacity: capacity,
            enabled: currentProfile.stacksEnabled,
            activeIndices: stackActiveIndices[displayID] ?? [:]
        )
        guard let slot = assignment.slot(containing: focused.identity), slot.members.count > 1 else { return }
        var indices = stackActiveIndices[displayID] ?? [:]
        indices[slot.index] = StackPlanner.nextActiveIndex(
            current: slot.activeIndex,
            memberCount: slot.members.count
        )
        stackActiveIndices[displayID] = indices
        applyLayouts()
        updateWindowToolbar()
        scheduleRefresh(delay: .milliseconds(60))
    }

    private func cancelPointerOperation() {
        pendingCancelledPointerUp = activeWindowDrag != nil || activeResizeDisplayID != nil
        if let displayID = activeResizeDisplayID {
            previewMainRatios.removeValue(forKey: displayID)
            activeResizeDisplayID = nil
        }
        activeWindowDrag = nil
        swapHighlight.hide()
        updateWindowToolbar()
        scheduleRefresh(delay: .milliseconds(24))
    }

    private func updateWindowToolbar() {
        guard isAuthorized, hasCompletedOnboarding, !isPaused else {
            windowToolbar.hide()
            return
        }
        let source: ManagedWindow?
        let sourceFrame: CGRect?
        if let drag = activeWindowDrag {
            source = drag.initialWindows.first(where: { $0.identity == drag.sourceID })
            sourceFrame = drag.currentFrame
        } else {
            source = windows.first(where: \.isFocused)
            sourceFrame = source?.frame
        }
        guard let source, let sourceFrame,
              let toolbarFrame = WindowToolbarGeometry.frame(for: sourceFrame) else {
            windowToolbar.hide()
            return
        }
        let hasSwapCandidate = windows.contains {
            $0.identity != source.identity
                && $0.displayID == source.displayID
                && isTilingEnabled(for: $0.bundleIdentifier)
                && !floatingWindowIDs.contains($0.identity)
        }
        let isApplicationExcluded = !isTilingEnabled(for: source.bundleIdentifier)
        let stack = currentStackAssignment(for: source.displayID)?.slot(containing: source.identity)
        windowToolbar.update(WindowToolbarState(
            frame: toolbarFrame,
            canDrag: source.isMovable,
            canSwap: hasSwapCandidate && !isApplicationExcluded,
            canMakeMain: hasSwapCandidate && !isApplicationExcluded,
            canCycleStack: (stack?.members.count ?? 0) > 1,
            stackPosition: stack.map { $0.activeIndex + 1 } ?? 0,
            stackCount: stack?.members.count ?? 0,
            isFloating: isApplicationExcluded || floatingWindowIDs.contains(source.identity),
            isApplicationExcluded: isApplicationExcluded
        ))
    }

    private func scheduleToolbarGeometryRefresh() {
        guard activeWindowDrag == nil else { return }
        toolbarGeometryTask?.cancel()
        toolbarGeometryTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(32))
            guard !Task.isCancelled, let self, self.isAuthorized else { return }
            let current = self.accessibility.scan()
            self.windows = current
            self.reconcileWindowOrder(with: current)
            self.updateWindowToolbar()
        }
    }

    private func swapFocused(toward direction: Direction) {
        guard let focused = windows.first(where: \.isFocused),
              let neighbor = windows
                .filter({ $0.displayID == focused.displayID && $0.identity != focused.identity })
                .compactMap({ window -> (ManagedWindow, CGFloat)? in
                    let dx = window.frame.midX - focused.frame.midX
                    let dy = window.frame.midY - focused.frame.midY
                    let primary = direction.isHorizontal ? dx : dy
                    guard direction.sign * primary > 0 else { return nil }
                    let cross = direction.isHorizontal ? abs(dy) : abs(dx)
                    return (window, abs(primary) + cross * 2)
                })
                .min(by: { $0.1 < $1.1 })?.0 else { return }

        var order = orderedWindowIDs[focused.displayID] ?? windows.filter { $0.displayID == focused.displayID }.map(\.identity)
        guard let first = order.firstIndex(of: focused.identity),
              let second = order.firstIndex(of: neighbor.identity) else { return }
        order.swapAt(first, second)
        orderedWindowIDs[focused.displayID] = order
        applyLayouts()
    }

    private func scheduleRefresh(delay: Duration = .milliseconds(180)) {
        refreshTask?.cancel()
        refreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.refreshNow()
        }
    }

    private func refreshNow() {
        isAuthorized = accessibility.isAuthorized
        guard isAuthorized else {
            windows = []
            floatingWindowIDs.removeAll()
            windowToolbar.hide()
            swapHighlight.hide()
            dismissTabView()
            if workspaceMode != .none {
                modeOverlay.hide()
                modeSnapshot = nil
                workspaceMode = .none
            }
            return
        }
        let current = accessibility.scan()
        windows = current
        displayIDs = DisplayDescriptor.current().map(\.id)
        if selectedDisplayID == nil || !displayIDs.contains(selectedDisplayID!) {
            selectedDisplayID = displayIDs.first
        }
        reconcileWindowOrder(with: current)
        if hasCompletedOnboarding && !isPaused && activeWindowDrag?.isMoving != true
            && !WorkspaceModePlanner.isLayoutLocked(workspaceMode) { applyLayouts() }
        if activeWindowDrag == nil { swapHighlight.hide() }
        if case .focus(let windowID) = workspaceMode,
           !windows.contains(where: { $0.identity == windowID }) {
            exitWorkspaceMode()
        }
        updateWindowToolbar()
    }

    private func reconcileWindowOrder(with current: [ManagedWindow]) {
        let presentIdentities = Set(current.map(\.identity))
        floatingWindowIDs.formIntersection(presentIdentities)
        for displayID in displayIDs {
            let present = current.filter { $0.displayID == displayID }.map(\.identity)
            var order = (orderedWindowIDs[displayID] ?? []).filter(present.contains)
            order.append(contentsOf: present.filter { !order.contains($0) })
            orderedWindowIDs[displayID] = order
        }
    }

    private func applyLayouts() {
        guard hasCompletedOnboarding, !isPaused else { return }
        let displays = DisplayDescriptor.current()
        var floatedCount = 0
        var moveFailed = false
        for display in displays {
            let enabled = windows.filter { window in
                guard window.displayID == display.id else { return false }
                let rule = store.settings.appRules[window.bundleIdentifier]
                return rule?.tilingEnabled != false && rule?.alwaysFloating != true
                    && !floatingWindowIDs.contains(window.identity)
            }
            let order = orderedWindowIDs[display.id] ?? []
            let ordered = enabled.sorted {
                (order.firstIndex(of: $0.identity) ?? Int.max) < (order.firstIndex(of: $1.identity) ?? Int.max)
            }
            let byIdentity = Dictionary(uniqueKeysWithValues: ordered.map { ($0.identity, $0) })
            let currentProfile = profile(for: display.id)
            let capacity = min(currentProfile.tileLimit, maximumTileCount(for: display.id))
            let assignment = StackPlanner.assign(
                order: ordered.map(\.identity),
                capacity: capacity,
                enabled: currentProfile.stacksEnabled,
                activeIndices: stackActiveIndices[display.id] ?? [:]
            )
            let representatives = assignment.representatives.compactMap { byIdentity[$0] }
            let placements = layoutEngine.placements(
                windows: representatives,
                profile: currentProfile,
                workArea: display.workArea
            )
            let frameByRepresentative = Dictionary(uniqueKeysWithValues: placements.map { ($0.identity, $0.frame) })
            var placedIDs = Set<WindowIdentity>()
            for slot in assignment.slots {
                guard let activeID = slot.activeMember, let frame = frameByRepresentative[activeID] else { continue }
                for memberID in slot.members {
                    guard let window = byIdentity[memberID] else { continue }
                    placedIDs.insert(memberID)
                    guard !approximatelyEqual(window.frame, frame) else { continue }
                    if !accessibility.move(window, to: frame) { moveFailed = true }
                }
                let raised = stackRaisedMembers[display.id] ?? [:]
                if raised[slot.index] != activeID, let activeWindow = byIdentity[activeID] {
                    if accessibility.raise(activeWindow) {
                        var updated = raised
                        updated[slot.index] = activeID
                        stackRaisedMembers[display.id] = updated
                    }
                }
            }
            let floated = ordered.filter { !placedIDs.contains($0.identity) }
            floatedCount += floated.count
            NSLog(
                "EW_DIAG LAYOUT_PLAN candidates=%ld slots=%ld placements=%ld floated=%ld",
                ordered.count, assignment.slots.count, placements.count, floated.count
            )
        }
        if moveFailed {
            lastError = "有窗口拒绝调整，已跳过该窗口。"
        } else if floatedCount > 0 {
            lastError = "\(floatedCount) 个窗口因最小尺寸或布局容量限制暂时浮动。"
        } else if lastError?.contains("窗口") == true {
            lastError = nil
        }
    }

    private func approximatelyEqual(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
        abs(lhs.minX - rhs.minX) < 2 && abs(lhs.minY - rhs.minY) < 2
            && abs(lhs.width - rhs.width) < 2 && abs(lhs.height - rhs.height) < 2
    }
}

private enum Direction: Equatable {
    case left, right, up, down

    var isHorizontal: Bool { self == .left || self == .right }
    var sign: CGFloat {
        switch self {
        case .left, .down: -1
        case .right, .up: 1
        }
    }
}

private struct ActiveWindowDrag {
    let sourceID: WindowIdentity
    let startPoint: CGPoint
    let initialFrame: CGRect
    var currentFrame: CGRect
    let initialWindows: [ManagedWindow]
    let movesSourceWithPointer: Bool
    var isMoving = false
}

private extension CGRect {
    var area: CGFloat { max(0, width) * max(0, height) }
}
