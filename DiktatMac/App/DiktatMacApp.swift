import AVFoundation
import NaturalLanguage
import SwiftUI
import UserNotifications
import UniformTypeIdentifiers
#if DEBUG
import WhisperKit
#endif

@main
struct DiktatMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, UNUserNotificationCenterDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private let menuBarStatusController = MenuBarStatusController()
    let appState = AppState()
    private lazy var recordingIndicator = RecordingIndicatorController(appState: appState)
    private lazy var mainWindow = MainWindowController(appState: appState)
    /// The short menu of the view "Kompakt" (spec OBF-01).
    private lazy var compactMenu = CompactMenuController(appState: appState) { [weak self] action in
        self?.perform(action)
    }
    /// Files opened before launch finished (e.g. "Open With" on a closed app).
    private var pendingAudioFile: URL?
    private var didFinishLaunching = false

    #if DEBUG || PILLDEMO
    /// Design check of the real pill window: a recording starts, a made-up voice runs, and the window content is
    /// saved a few times, so it shows whether the label comes and goes and the bars move in the real panel.
    private func runPillDemo(_ folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var level: Float = 0
        recordingIndicator.levelSource = { level }
        recordingIndicator.update(to: .recording(.tapTalk))
        let started = Date()
        var shots = [(0.5, "a"), (1.3, "b"), (2.1, "c"), (3.7, "d"), (4.6, "e"), (5.4, "f")]
        while let next = shots.first {
            let elapsed = Date().timeIntervalSince(started)
            // a voice like a webcam microphone hears it: pauses, words up to 0.39
            level = elapsed < 0.2 ? 0 : Float(abs(sin(elapsed * 5.3)) * 0.39 * (0.5 + 0.5 * sin(elapsed * 1.7)))
            if elapsed >= next.0 {
                shots.removeFirst()
                if let rep = recordingIndicator.debugImage(), let data = rep.representation(using: .png, properties: [:]) {
                    try? data.write(to: folder.appendingPathComponent("pill-\(next.1).png"))
                }
            }
            try? await Task.sleep(for: .milliseconds(20))
        }
        recordingIndicator.update(to: .idle)
    }
    /// Like the pill demo, but through the real path: a hotkey-style dictation starts with the real microphone,
    /// and the window is saved while the real recorder level feeds the bars. Nothing is stopped or pasted.
    /// Opens the real main window and closes it again, and notes what the Dock icon (activation policy) did.
    private func runWindowCheck(_ folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var log = "start policy: \(NSApp.activationPolicy().rawValue) (1 = accessory)\n"
        try? await Task.sleep(for: .seconds(1.5))
        appState.onOpenMainWindow?(.start)
        try? await Task.sleep(for: .seconds(1.5))
        log += "window open: \(mainWindow.isOpen), policy: \(NSApp.activationPolicy().rawValue) (0 = regular), menu items: \(NSApp.mainMenu?.items.count ?? 0)\n"
        if let rep = mainWindow.debugImage(), let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: folder.appendingPathComponent("window-open.png"))
        }
        mainWindow.debugClose()
        try? await Task.sleep(for: .seconds(0.8))
        log += "after close: open \(mainWindow.isOpen), policy: \(NSApp.activationPolicy().rawValue)\n"
        appState.onOpenMainWindow?(.modes)
        try? await Task.sleep(for: .seconds(1))
        log += "reopened: \(mainWindow.isOpen), policy: \(NSApp.activationPolicy().rawValue), page: \(appState.mainWindowPage.rawValue)\n"
        try? log.write(to: folder.appendingPathComponent("window.txt"), atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }

    private func runPillLive(_ folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? await Task.sleep(for: .seconds(1.5))
        appState.startWorkflow(.tapTalk, source: .hotkeyBackground)
        let started = Date()
        var log = "t,workflowLevel,menuStatus,phase\n"
        var shots = [(1.0, "a"), (2.0, "b"), (3.5, "c"), (5.0, "d"), (6.5, "e")]
        while Date().timeIntervalSince(started) < 8 {
            let elapsed = Date().timeIntervalSince(started)
            let level = appState.activeWorkflow?.audioLevel ?? -1
            log += "\(String(format: "%.2f", elapsed)),\(level),\(appState.menuBarStatus),\(String(describing: appState.activeWorkflow?.phase))\n"
            if let next = shots.first, elapsed >= next.0 {
                shots.removeFirst()
                if let rep = recordingIndicator.debugImage(), let data = rep.representation(using: .png, properties: [:]) {
                    try? data.write(to: folder.appendingPathComponent("live-\(next.1).png"))
                }
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        try? log.write(to: folder.appendingPathComponent("live.csv"), atomically: true, encoding: .utf8)
        // The app quits mid-recording, so nothing is transcribed or pasted.
        NSApp.terminate(nil)
    }
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG || PILLDEMO
        if let path = UserDefaults.standard.string(forKey: "DiktatWindowCheck") {
            Task { await runWindowCheck(URL(fileURLWithPath: path)) }
        }
        if let path = UserDefaults.standard.string(forKey: "DiktatPillLive") {
            Task { await runPillLive(URL(fileURLWithPath: path)) }
        }
        #endif
        #if DEBUG || PILLDEMO
        if let path = UserDefaults.standard.string(forKey: "DiktatPillDemo") {
            NSApp.setActivationPolicy(.accessory)
            Task {
                await runPillDemo(URL(fileURLWithPath: path))
                NSApp.terminate(nil)
            }
            return
        }
        #endif
        #if DEBUG
        if let folder = MacSnapshots.folder {
            NSApp.setActivationPolicy(.prohibited)
            MacSnapshots.render(appState: appState, to: folder)
            NSApp.terminate(nil)
            return
        }
        if let file = MacMeetingCheck.file {
            NSApp.setActivationPolicy(.prohibited)
            Task {
                await MacMeetingCheck.run(file)
                NSApp.terminate(nil)
            }
            return
        }
        if let files = MacVoiceCheck.files {
            NSApp.setActivationPolicy(.prohibited)
            Task {
                await MacVoiceCheck.run(files)
                NSApp.terminate(nil)
            }
            return
        }
        if let path = UserDefaults.standard.string(forKey: "DiktatMicRestartCheck") {
            // A permission question needs an app that may show windows.
            NSApp.setActivationPolicy(.accessory)
            Task {
                await MacMicRestartCheck.run(writingTo: URL(fileURLWithPath: path))
                NSApp.terminate(nil)
            }
            return
        }
        if let path = UserDefaults.standard.string(forKey: "DiktatSystemSoundCheck") {
            // A permission question needs an app that may show windows.
            NSApp.setActivationPolicy(.accessory)
            Task {
                await MacSystemSoundCheck.run(playing: URL(fileURLWithPath: path))
                NSApp.terminate(nil)
            }
            return
        }
        if let name = UserDefaults.standard.string(forKey: "DiktatInstallModel") {
            NSApp.setActivationPolicy(.prohibited)
            Task {
                do {
                    let url = try await LocalTranscriptionService.shared.downloadAndInstall(modelName: name) { fraction in
                        if Int(fraction * 100) % 10 == 0 { print("download \(Int(fraction * 100)) %") }
                    }
                    print("installed: \(url.lastPathComponent)")
                } catch {
                    print("install failed: \(error.localizedDescription)")
                }
                NSApp.terminate(nil)
            }
            return
        }
        if let path = UserDefaults.standard.string(forKey: "DiktatTranscribeCheck") {
            NSApp.setActivationPolicy(.prohibited)
            Task {
                await MacTranscribeCheck.run(URL(fileURLWithPath: path))
                NSApp.terminate(nil)
            }
            return
        }
        if let microphone = UserDefaults.standard.string(forKey: "DiktatLiveNotesCheck") {
            NSApp.setActivationPolicy(.prohibited)
            Task {
                await MacLiveNotesCheck.run(microphone: URL(fileURLWithPath: microphone))
                NSApp.terminate(nil)
            }
            return
        }
        if let id = UserDefaults.standard.string(forKey: "DiktatLocalModelInstall") {
            NSApp.setActivationPolicy(.prohibited)
            Task {
                await MacLocalModelInstall.run(id)
                NSApp.terminate(nil)
            }
            return
        }
        if let file = MacMeetingCompare.output {
            NSApp.setActivationPolicy(.prohibited)
            Task {
                await MacMeetingCompare.run(file)
                NSApp.terminate(nil)
            }
            return
        }
        if let file = MacSummaryCheck.file {
            NSApp.setActivationPolicy(.prohibited)
            Task {
                await MacSummaryCheck.run(file)
                NSApp.terminate(nil)
            }
            return
        }
        if let file = MacSystemAudioRestartCheck.file {
            NSApp.setActivationPolicy(.prohibited)
            Task {
                await MacSystemAudioRestartCheck.run(file)
                NSApp.terminate(nil)
            }
            return
        }
        if let folder = MacSystemAudioCheck.folder {
            NSApp.setActivationPolicy(.prohibited)
            Task {
                await MacSystemAudioCheck.run(folder)
                NSApp.terminate(nil)
            }
            return
        }
        if let folder = MacLocalLLMCheck.folder {
            NSApp.setActivationPolicy(.prohibited)
            Task {
                await MacLocalLLMCheck.run(folder)
                NSApp.terminate(nil)
            }
            return
        }
        #endif
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        if let button = statusItem.button {
            menuBarStatusController.attach(to: button)
            button.action = #selector(statusItemClicked)
            button.target = self
        }

        popover = NSPopover()
        popover.contentSize = NSSize(width: MenuBarView.width, height: 480)
        popover.behavior = .transient
        popover.delegate = self
        popover.contentViewController = GlassPopoverHostingController(
            rootView: MenuBarView(appState: appState),
            width: MenuBarView.width
        )

        NSApp.setActivationPolicy(.accessory)

        // Hotkey events
        appState.hotkeyService.onHotkeyEvent = { [weak self] event in
            self?.handleHotkeyEvent(event)
        }
        appState.hotkeyService.isWorkflowRunning = { [weak self] in
            guard let active = self?.appState.activeWorkflow, case .running = active.phase else { return false }
            return true
        }
        appState.onMenuBarStatusChange = { [weak self] status in
            self?.menuBarStatusController.update(to: status)
            self?.recordingIndicator.update(to: status)
        }
        appState.onRecordingIndicatorSettingChange = { [weak self] in
            self?.recordingIndicator.settingChanged()
        }
        appState.onOpenMainWindow = { [weak self] page in
            self?.openMainWindow(page)
        }
        appState.onWhatsNewChange = { [weak self] unseen in
            self?.menuBarStatusController.showsNewBadge = unseen
        }
        appState.onMeetingProblemChange = { [weak self] problem in
            self?.menuBarStatusController.meetingProblem = problem
        }
        menuBarStatusController.levelProvider = { [appState] in appState.activeWorkflow?.audioLevel ?? 0 }
        menuBarStatusController.showsNewBadge = appState.hasUnseenWhatsNew
        appState.hotkeyService.start()
        appState.appUpdateService.startIfConfigured()
        UNUserNotificationCenter.current().delegate = self

        // Listen for popover dismiss requests (from auto-paste)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDismissPopover),
            name: .dismissPopover,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(showPopoverOnRequest),
            name: .showWhatsNew,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(showPopoverOnRequest),
            name: .showPopover,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(chooseAudioFile(_:)),
            name: .chooseAudioFile,
            object: nil
        )

        didFinishLaunching = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let url = self.pendingAudioFile {
                self.pendingAudioFile = nil
                self.transcribeAudioFile(url)
            } else {
                self.showOnboardingIfNeeded()
            }
        }
    }

    // MARK: - Main window

    /// The window is for what needs room; the popover closes when it opens.
    private func openMainWindow(_ page: MainWindowPage?) {
        popover.performClose(nil)
        appState.isPopoverShown = false
        mainWindow.show(page: page)
    }

    // MARK: - Short menu (spec OBF-01)

    /// The menu is built for this click and gone again after it; the symbol keeps its own action,
    /// so the view can change from one click to the next.
    private func showCompactMenu() {
        appState.refreshBeforeShowing()
        statusItem.menu = compactMenu.makeMenu()
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    private func perform(_ action: CompactMenu.Action) {
        switch action {
        case .startDictation:
            // Like the shortcut: the menu did not take the focus, so the text goes to the app in front.
            appState.startWorkflow(.tapTalk, source: .hotkeyBackground)
            appState.dictationStartedFromMenu = appState.activeWorkflow != nil
        case .stopDictation:
            appState.stopCurrentWorkflow()
        case .openWindow:
            openMainWindow(.start)
        case .openMeetings:
            // "Meeting starten …" is for a new one: a result left open earlier makes way, as
            // after a click on the notification. A running meeting is not touched by this.
            appState.meeting.close()
            openMainWindow(.meetings)
        case .chooseAudioFile:
            NotificationCenter.default.post(name: .chooseAudioFile, object: nil)
        case .copyLastText:
            if let entry = appState.history.entries.first {
                appState.copyToClipboard(entry.text)
            }
        case .selectMicrophone(let uid):
            appState.selectMicrophone(uid: uid)
        case .selectCleanup(let level):
            appState.appSettings.speechCleanupLevel = level
        case .openSettings:
            openMainWindow(.settings)
        case .checkForUpdates:
            appState.appUpdateService.checkForUpdates()
        case .showNews:
            openMainWindow(.whatsNew)
        case .quit:
            NSApp.terminate(nil)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // MARK: - Notifications

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    /// A click on "Soll Diktat das Meeting aufnehmen?" opens the meeting page, set to an online meeting.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        if info["diktatAction"] as? String == MeetingNotifier.showAction {
            let id = (info["meeting"] as? String).flatMap(UUID.init(uuidString:))
            await MainActor.run {
                // The evaluated meeting, or the meeting page when it is gone or one is running.
                if let id, appState.meeting.store.meeting(id: id) != nil { appState.meeting.show(id) }
                openMainWindow(.meetings)
            }
            return
        }
        guard info["diktatAction"] as? String == MeetingNotifier.prepareAction else { return }
        await MainActor.run {
            UserDefaults.standard.set(MeetingSource.online.rawValue, forKey: MeetingSource.storageKey)
            // An earlier meeting may still be open; the click is for the start page.
            appState.meeting.close()
            appState.mainWindowPage = .meetings
            openMainWindow(.meetings)
        }
    }

    /// Starting Diktat again from Finder or Spotlight while it runs in the menu bar opens the window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard didFinishLaunching else { return true }
        openMainWindow(nil)
        return false
    }

    // MARK: - Audio files

    /// Finder "Open With", dragging onto the app icon, or `open -a Diktat file.ogg`.
    func applicationWillTerminate(_ notification: Notification) {
        // A meeting being recorded stays readable and can be evaluated after the next launch.
        appState.meeting.finishBeforeQuit()
        appState.restoreAudioOutput()
        // Quitting right after a dictation still gives the previous clipboard back.
        ClipboardPasteService.shared.settleNow()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first(where: Self.isAudioFile) else { return }
        guard didFinishLaunching else {
            pendingAudioFile = url
            return
        }
        transcribeAudioFile(url)
    }

    @objc private func chooseAudioFile(_ notification: Notification) {
        let fromWindow = notification.object as? String == AudioFileRequest.window
        // A transient popover would close under the panel anyway; reopen it with the result.
        popover.performClose(nil)
        appState.isPopoverShown = false
        NSApp.activate(ignoringOtherApps: true)

        let panel = NSOpenPanel()
        panel.title = String(localized: "Audiodatei transkribieren")
        panel.message = String(localized: "Sprachmemo, WhatsApp-Sprachnachricht oder andere Audiodatei w\u{00E4}hlen")
        panel.prompt = String(localized: "Transkribieren")
        panel.allowedContentTypes = [.audio]
        panel.allowsMultipleSelection = false
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if fromWindow {
            // Asked from the window: the result belongs there, not in the menu.
            appState.audioFile.transcribe(url, appState: appState)
            return
        }
        transcribeAudioFile(url)
    }

    private func transcribeAudioFile(_ url: URL) {
        appState.audioFile.transcribe(url, appState: appState)
        if appState.usesCompactMenu {
            // Progress and result belong to the window (spec OBF-01-AK09, RF08).
            openMainWindow(.audioFile)
            return
        }
        appState.page = .audioFile
        showPopover()
    }

    private static func isAudioFile(_ url: URL) -> Bool {
        guard let type = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType else {
            return ["ogg", "opus", "oga", "m4a", "mp3", "wav", "aiff", "caf", "aac"].contains(url.pathExtension.lowercased())
        }
        return type.conforms(to: .audio)
    }

    /// Somebody asks for the window of the menu bar: the release note after a dictation, the
    /// setup assistant, a hint. With the short menu only the assistant still opens there.
    @objc private func showPopoverOnRequest() {
        guard !popover.isShown, !appState.usesCompactMenu else { return }
        appState.prepareForPopoverPresentation()
        showPopover()
    }

    @objc private func handleDismissPopover() {
        appState.isPopoverShown = false
        popover.performClose(nil)
    }

    /// Mode chosen at key down per shortcut, so key up (hold mode) stops the same workflow.
    private var shortcutModes: [WorkflowType: WorkflowType] = [:]

    private func handleHotkeyEvent(_ event: HotkeyEvent) {
        switch event {
        case .down(let shortcut):
            let mode: WorkflowType
            if let previous = shortcutModes[shortcut],
               let active = appState.activeWorkflow,
               active.type == previous,
               active.phase.isActive {
                // Second press in "Drücken" mode stops what the first press started,
                // even though Diktat itself is frontmost by now.
                mode = previous
            } else {
                mode = appState.modeForShortcut(
                    shortcut,
                    frontmostApp: NSWorkspace.shared.frontmostApplication
                )
            }
            shortcutModes[shortcut] = mode
            handleHotkeyDown(mode)
        case .up(let shortcut):
            handleHotkeyUp(shortcutModes[shortcut] ?? shortcut)
        case .escape:
            // In both modes: a recording stops and is transcribed, a transcription or
            // rewrite still running is cancelled before it pastes.
            if let active = appState.activeWorkflow, case .running = active.phase {
                appState.stopCurrentWorkflow()
            }
        }
    }

    private func handleHotkeyDown(_ type: WorkflowType) {
        // In toggle mode, any workflow shortcut finishes the current recording.
        // Do this before checking the requested mode: it may not be configured.
        if appState.appSettings.hotkeyMode == .toggle,
           let active = appState.activeWorkflow,
           case .running = active.phase {
            if active.isRecording {
                appState.stopCurrentWorkflow()
            }
            // A second stop during transcription would cancel its result.
            return
        }

        guard appState.isWorkflowAvailable(type) else {
            // Missing model or AI setup: say so instead of silently ignoring the shortcut.
            guard !popover.isShown else { return }
            if appState.usesCompactMenu {
                // The start page says what is missing (spec OBF-01-RF02).
                appState.refreshBeforeShowing()
                appState.unavailableMode = type
                openMainWindow(.start)
                return
            }
            appState.prepareForPopoverPresentation()
            if appState.page != .whatsNew {
                appState.page = .main
            }
            showPopover()
            return
        }

        let mode = appState.appSettings.hotkeyMode

        switch mode {
        case .hold:
            // The previous dictation is still being transcribed: starting now would cancel it.
            // It finishes first, as in "Drücken".
            if let active = appState.activeWorkflow, case .running = active.phase, !active.isRecording {
                return
            }
            // A recording started from the short menu has no key held for it. Starting anew
            // would throw away what was said, so the shortcut ends it; the release that
            // follows finds no recording and does nothing.
            if appState.dictationStartedFromMenu, appState.activeWorkflow?.isRecording == true {
                appState.stopCurrentWorkflow()
                return
            }
            // Hold mode: start recording on key down
            appState.startWorkflow(type, source: .hotkeyBackground)

        case .toggle:
            if appState.appSettings.showsRecordingIndicator || appState.usesCompactMenu {
                // The pill shows the recording, so the menu stays closed and the text goes
                // back to the app in use. Pressing again, Escape or a click on the pill stops.
                // With the short menu and no pill the symbol shows it, and the menu offers
                // "Aufnahme stoppen" (spec OBF-01-RF03).
                appState.startWorkflow(type, source: .hotkeyBackground)
            } else {
                appState.prepareForPopoverPresentation()
                appState.startWorkflow(type, source: .manual)
                showPopover()
            }
        }
    }

    private func handleHotkeyUp(_ type: WorkflowType) {
        let mode = appState.appSettings.hotkeyMode

        guard mode == .hold else { return }

        // Hold mode: stop recording on key release
        if let active = appState.activeWorkflow,
           active.type == type {
            // Only a recording stops on release; a release during the transcription (after the
            // pill or Escape ended the recording) would cancel its result.
            if active.isRecording {
                appState.stopCurrentWorkflow()
            }
        }
    }

    @objc private func statusItemClicked() {
        if popover.isShown {
            popover.performClose(nil)
            appState.isPopoverShown = false
        } else if appState.usesCompactMenu {
            showCompactMenu()
        } else {
            appState.prepareForPopoverPresentation()
            showPopover()
        }
    }

    private func showOnboardingIfNeeded() {
        guard appState.shouldShowOnboarding else { return }
        appState.prepareForPopoverPresentation()
        showPopover()
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        appState.isPopoverShown = true
        NSApp.activate(ignoringOtherApps: true)

        // Transparent window so the HUD material shows through, as in _Space.
        DispatchQueue.main.async { [weak self] in
            guard let window = self?.popover.contentViewController?.view.window else { return }
            window.isOpaque = false
            window.backgroundColor = .clear
        }
    }

    nonisolated func popoverDidClose(_ notification: Notification) {
        Task { @MainActor in
            appState.isPopoverShown = false
            switch appState.currentPhase {
            case .done, .error:
                appState.resetCurrentWorkflow()
            default:
                // Keep a running file transcription visible for the next opening.
                if appState.page == .audioFile, appState.audioFile.isWorking { break }
                appState.page = .main
            }
        }
    }
}

#if DEBUG
/// Design reviews: `-DiktatSnapshotDir /path` renders the popover pages, the settings
/// panes and the recording pill to PNG files, light and dark, and quits. No status item,
/// no hotkeys, nothing is recorded. Not compiled into Release builds.
/// How alike the voices of several recordings are, to set the limits of `VoiceMatching` from
/// real audio: `-DiktatVoiceCheck /a.wav,/b.wav`. Prints the people of each file, how similar
/// each is to each person of the other files, and what a library that knows everybody of the
/// first file would do with the others. Stores nothing.
@MainActor
enum MacVoiceCheck {
    static var files: [URL]? {
        UserDefaults.standard.string(forKey: "DiktatVoiceCheck").map {
            $0.split(separator: ",").map { URL(fileURLWithPath: String($0)) }
        }
    }

    static func run(_ files: [URL]) async {
        var analyses: [(name: String, analysis: SpeakerDiarizer.Analysis)] = []
        for file in files {
            do {
                let wav = try AudioFileConverter.convertToWAV(file)
                defer { try? FileManager.default.removeItem(at: wav.url) }
                let analysis = try await SpeakerDiarizer.shared.analysis(of: wav.url)
                analyses.append((file.deletingPathExtension().lastPathComponent, analysis))
                print("\(file.lastPathComponent): \(Int(wav.duration)) s")
                for speaker in analysis.prints.keys.sorted() {
                    let seconds = Int(analysis.speech[speaker] ?? 0)
                    print("  Person \(speaker): \(seconds) s Sprache, Abdruck mit \(analysis.prints[speaker]?.count ?? 0) Werten")
                }
            } catch {
                print("\(file.lastPathComponent): FEHLER \(error.localizedDescription)")
            }
        }
        for (index, a) in analyses.enumerated() {
            for b in analyses.dropFirst(index + 1) {
                print("\n\(a.name) / \(b.name)")
                for (speakerA, printA) in a.analysis.prints.sorted(by: { $0.key < $1.key }) {
                    let row = b.analysis.prints.sorted { $0.key < $1.key }.map { speakerB, printB in
                        String(format: "P%d %.2f", speakerB, VoiceMatching.similarity(printA, printB))
                    }
                    print("  P\(speakerA): " + row.joined(separator: "   "))
                }
            }
        }
        guard let first = analyses.first else { return }
        var library = VoiceLibrary()
        let firstID = UUID()
        library.register(meetingID: firstID, prints: first.analysis.prints, speech: first.analysis.speech, enabled: true, now: Date())
        for speaker in first.analysis.prints.keys {
            library.name(speaker: speaker, in: firstID, as: "\(first.name)-P\(speaker)", remember: true, enabled: true, now: Date())
        }
        print("\nBekannt aus \(first.name): " + library.voices.map(\.name).sorted().joined(separator: ", "))
        for other in analyses.dropFirst() {
            let id = UUID()
            let names = library.register(meetingID: id, prints: other.analysis.prints, speech: other.analysis.speech, enabled: true, now: Date())
            for speaker in other.analysis.prints.keys.sorted() {
                let outcome = names[speaker].map { "erkannt als \($0)" }
                    ?? library.suggestion(for: speaker, in: id).map { "Frage: Ist das \($0.name)?" }
                    ?? "unbekannt"
                print("  \(other.name) P\(speaker): \(outcome)")
            }
        }
        diskCheck(first.analysis)
    }

    /// Writes voices to a throwaway file like the app does and prints what lies on disk.
    private static func diskCheck(_ analysis: SpeakerDiarizer.Analysis) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("diktat-voicecheck-\(UUID().uuidString)", isDirectory: true)
        let file = folder.appendingPathComponent(".voiceprints")
        defer { try? FileManager.default.removeItem(at: folder) }
        let meetingID = UUID()
        let store = VoiceprintStore(persistent: true, fileURL: file)
        store.register(meetingID: meetingID, prints: analysis.prints, speech: analysis.speech, enabled: true)
        store.name(speaker: 1, in: meetingID, as: "Anna Beispiel", remember: true, enabled: true)

        let data = (try? Data(contentsOf: file)) ?? Data()
        let attributes = try? FileManager.default.attributesOfItem(atPath: file.path)
        let mode = (attributes?[.posixPermissions] as? NSNumber)?.intValue ?? 0
        let excluded = (try? file.resourceValues(forKeys: [.isExcludedFromBackupKey]))?.isExcludedFromBackup ?? false
        let readable = data.range(of: Data("Anna Beispiel".utf8)) != nil || (try? JSONSerialization.jsonObject(with: data)) != nil
        let reloaded = VoiceprintStore(persistent: true, fileURL: file)
        print("\nAblage: \(data.count) Bytes, Rechte \(String(mode, radix: 8)), vom Backup ausgenommen: \(excluded)")
        print("  Klartext lesbar: \(readable), nach Neustart gleich: \(reloaded.library == store.library), bekannte Stimmen: \(reloaded.voices.map(\.name))")
        store.removeAll()
        print("  nach \u{00AB}Alle l\u{00F6}schen\u{00BB} Datei vorhanden: \(FileManager.default.fileExists(atPath: file.path))")
    }
}

/// Runs the meeting evaluation on an audio file and prints the result, without microphone,
/// keychain or stored meetings: `-DiktatMeetingCheck /path/to/file.m4a`. Uses the installed
/// Parakeet model and downloads the speaker models if they are missing.
@MainActor
enum MacMeetingCheck {
    static var file: URL? {
        UserDefaults.standard.string(forKey: "DiktatMeetingCheck").map { URL(fileURLWithPath: $0) }
    }

    static func run(_ file: URL) async {
        let store = MeetingStore(persistent: false)
        // Only the on-device model, so no API key is read from the keychain.
        let summarizes = TextRewriter.isLocalAvailable && !UserDefaults.standard.bool(forKey: "DiktatMeetingNoSummary")
        // `-DiktatMeetingVoices /path/to/file` recognises voices with a library kept in that
        // file (never the real one), so two runs show a voice named in the first being
        // recognised in the second. `-DiktatMeetingNames "1=Anna,2=Ben"` names people after
        // the evaluation, with the tick "Stimme für künftige Meetings merken".
        let voices = UserDefaults.standard.string(forKey: "DiktatMeetingVoices").map {
            VoiceprintStore(persistent: true, fileURL: URL(fileURLWithPath: $0))
        }
        let controller = MeetingController(store: store, voices: voices) {
            MeetingController.Settings(
                language: "de",
                postProcessor: TranscriptPostProcessor(
                    customTerms: [], replacements: [], correctCustomTerms: false, removeFillerWords: true,
                    language: "de", isDictionaryWord: DictionaryWordChecker.isKnownWord
                ),
                summarizes: summarizes,
                recognisesVoices: voices != nil
            )
        }
        var audioURL: URL?
        var systemAudioURL: URL?
        defer {
            if let audioURL { try? FileManager.default.removeItem(at: audioURL) }
            if let systemAudioURL { try? FileManager.default.removeItem(at: systemAudioURL) }
        }
        do {
            let wav = try AudioFileConverter.convertToWAV(file)
            let record = MeetingRecord(
                id: UUID(), createdAt: Date(), title: MeetingRecord.title(startedAt: Date()),
                duration: wav.duration, status: .pending
            )
            try FileManager.default.createDirectory(at: MeetingStore.directoryURL, withIntermediateDirectories: true)
            if UserDefaults.standard.bool(forKey: "DiktatMeetingSystemOnly") {
                // `-DiktatMeetingSystemOnly YES`: the file is the Mac's sound, there is no microphone track.
                try FileManager.default.moveItem(at: wav.url, to: record.systemAudioURL)
                systemAudioURL = record.systemAudioURL
            } else {
                try FileManager.default.moveItem(at: wav.url, to: record.audioURL)
                audioURL = record.audioURL
            }
            // `-DiktatMeetingSystemTrack /path` evaluates it as an online meeting.
            if let system = UserDefaults.standard.string(forKey: "DiktatMeetingSystemTrack") {
                try? FileManager.default.removeItem(at: record.systemAudioURL)
                try FileManager.default.copyItem(at: URL(fileURLWithPath: system), to: record.systemAudioURL)
                systemAudioURL = record.systemAudioURL
            }
            store.upsert(record)
            print("Audio: \(Int(wav.duration)) s, summary on device: \(summarizes)")

            let started = Date()
            var lastStep = ""
            controller.process(record.id)
            while true {
                try await Task.sleep(for: .milliseconds(200))
                let elapsed = String(format: "%.1f s", Date().timeIntervalSince(started))
                switch controller.phase {
                case .processing(let step) where step != lastStep:
                    print("[\(elapsed)] \(step)")
                    lastStep = step
                case .showing(let id):
                    print("[\(elapsed)] fertig")
                    guard let result = store.meeting(id: id) else { return }
                    if let notice = controller.notice { print("Hinweis: \(notice)") }
                    print("\nPersonen: \(result.speakers.count)\n\n" + result.transcriptText)
                    if voices != nil {
                        print("\n--- Stimmen ---")
                        for speaker in result.speakers {
                            let state = controller.isRecognised(speaker, in: id) ? "erkannt"
                                : controller.suggestedName(for: speaker, in: id).map { "Frage: Ist das \($0)?" }
                                ?? (controller.canRememberVoice(of: speaker, in: id) ? "unbekannt, lernbar" : "kein Abdruck")
                            print("\(result.name(for: speaker)): \(state)")
                        }
                        for pair in (UserDefaults.standard.string(forKey: "DiktatMeetingNames") ?? "").split(separator: ",") {
                            let parts = pair.split(separator: "=")
                            guard parts.count == 2, let speaker = Int(parts[0]) else { continue }
                            controller.rename(speaker: speaker, to: String(parts[1]), in: id, rememberVoice: true)
                        }
                        print("Bekannte Stimmen: " + (voices?.voices.map { "\($0.name) (\($0.meetingCount))" }.joined(separator: ", ") ?? ""))
                    }
                    print("\n--- Zusammenfassung ---\n" + (result.summary ?? result.summaryNote ?? "keine"))
                    return
                case .failed(let message, _):
                    print("[\(elapsed)] FEHLER: \(message)")
                    return
                default:
                    continue
                }
            }
        } catch {
            print("FEHLER: \(error.localizedDescription)")
        }
    }
}

/// Online-call capture without the meeting UI: `-DiktatSystemAudioCheck /folder` records
/// the system sound and the microphone side by side (`-DiktatSystemAudioSeconds 45`,
/// `-DiktatVoiceProcessing NO` for the raw microphone) and lists the apps that use
/// audio, then quits. Evaluate the files with `-DiktatMeetingCheck`.
@MainActor
enum MacSystemAudioCheck {
    static var folder: URL? {
        UserDefaults.standard.string(forKey: "DiktatSystemAudioCheck").map { URL(fileURLWithPath: $0) }
    }

    static func run(_ folder: URL) async {
        guard #available(macOS 14.2, *) else {
            print("Systemton braucht macOS 14.2 oder neuer.")
            return
        }
        let defaults = UserDefaults.standard
        let seconds = defaults.integer(forKey: "DiktatSystemAudioSeconds") > 0 ? defaults.integer(forKey: "DiktatSystemAudioSeconds") : 45
        let voiceProcessing = defaults.object(forKey: "DiktatVoiceProcessing") == nil || defaults.bool(forKey: "DiktatVoiceProcessing")

        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            print("FEHLER: kein Mikrofonzugriff.")
            return
        }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let suffix = voiceProcessing ? "vp" : "raw"
        let systemURL = folder.appendingPathComponent("system.caf")
        let micURL = folder.appendingPathComponent("mic-\(suffix).caf")

        printAudioApps("Vorher")
        let system = SystemAudioCapture()
        let microphone = MicrophoneCheckRecorder()
        do {
            // Voice processing rebuilds the audio devices when it starts, so the tap
            // comes second and attaches to the devices as they are then.
            let outputUID = try CoreAudioProperty.defaultOutputUID()
            try microphone.start(writingTo: micURL, voiceProcessing: voiceProcessing)
            try await Task.sleep(for: .seconds(1))
            print("Ausgabegerät vorher \(outputUID), jetzt \((try? CoreAudioProperty.defaultOutputUID()) ?? "?")")
            try system.start(writingTo: systemURL, outputUID: outputUID)
        } catch {
            print("FEHLER: \(error.localizedDescription)")
            system.stop()
            microphone.stop()
            return
        }
        print("Systemton: \(system.format?.description ?? "?")")
        print("Mikrofon (Echo-Unterdrückung \(voiceProcessing ? "an" : "aus")): \(microphone.format?.description ?? "?")")
        print("Aufnahme läuft \(seconds) s ...")

        for elapsed in stride(from: 10, through: seconds, by: 10) {
            try? await Task.sleep(for: .seconds(10))
            print("[\(elapsed) s] Pegel Systemton \(String(format: "%.3f", system.peak)), Mikrofon \(String(format: "%.3f", microphone.peak))")
        }
        try? await Task.sleep(for: .seconds(seconds % 10))
        system.stop()
        microphone.stop()

        printAudioApps("Während der Aufnahme")
        print("Fertig:\n  \(systemURL.path) (Spitze \(String(format: "%.3f", system.peak)))\n  \(micURL.path) (Spitze \(String(format: "%.3f", microphone.peak)))")
        if system.peak == 0 {
            print("HINWEIS: Systemton ist still. Fehlt die Freigabe unter Datenschutz & Sicherheit > Bildschirm- und Systemaudioaufnahme?")
        }
    }

    @available(macOS 14.2, *)
    private static func printAudioApps(_ label: String) {
        let active = AudioProcesses.all().filter { $0.isRunningInput || $0.isRunningOutput }
        print("\(label), Apps mit Audio:")
        for process in active {
            print("  \(process.bundleID)\(process.isRunningInput ? " [Mikrofon]" : "")\(process.isRunningOutput ? " [Ausgabe]" : "")")
        }
    }
}

/// `-DiktatSystemAudioRestartCheck /path/system.caf` records the Mac's sound for 12 s and
/// stops the device after 4 s, as when headphones are unplugged. The capture should move to
/// the current output and fill the gap, so the file is as long as the recording took.
/// Without the permission the sound is silent, which is enough for the timing.
@MainActor
enum MacSystemAudioRestartCheck {
    static var file: URL? {
        UserDefaults.standard.string(forKey: "DiktatSystemAudioRestartCheck").map { URL(fileURLWithPath: $0) }
    }

    static func run(_ file: URL) async {
        guard #available(macOS 14.2, *) else {
            print("Systemton braucht macOS 14.2 oder neuer.")
            return
        }
        let capture = SystemAudioCapture()
        capture.onOutputChange = { error in
            print("Ausgabe gewechselt: \(error.map { "FEHLER \($0.localizedDescription)" } ?? "weiter auf \((try? CoreAudioProperty.defaultOutputUID()) ?? "?")")")
        }
        let started = Date()
        do {
            try capture.start(writingTo: file)
        } catch {
            print("FEHLER: \(error.localizedDescription)")
            capture.stop()
            return
        }
        try? await Task.sleep(for: .seconds(4))
        print("Ger\u{00E4}t gestoppt nach \(String(format: "%.1f", Date().timeIntervalSince(started))) s")
        capture.simulateOutputLoss()
        try? await Task.sleep(for: .seconds(8))
        capture.stop()
        let elapsed = Date().timeIntervalSince(started)
        guard let recorded = try? AVAudioFile(forReading: file) else {
            print("FEHLER: Datei nicht lesbar.")
            return
        }
        let seconds = Double(recorded.length) / recorded.fileFormat.sampleRate
        print(String(format: "Aufnahme %.2f s, Datei %.2f s, Abweichung %.2f s", elapsed, seconds, elapsed - seconds))
    }
}

/// Compares meeting summaries: `-DiktatSummaryCheck transcript.txt` summarizes with the
/// on-device model like the app does, or, with `-DiktatSummaryEndpoint
/// http://localhost:1234/v1 -DiktatSummaryModel <id>`, with that OpenAI-compatible model:
/// same instructions, temperature 0, no keychain.
@MainActor
enum MacSummaryCheck {
    static var file: URL? {
        UserDefaults.standard.string(forKey: "DiktatSummaryCheck").map { URL(fileURLWithPath: $0) }
    }

    static func run(_ file: URL) async {
        guard let transcript = try? String(contentsOf: file, encoding: .utf8) else {
            print("FEHLER: Datei nicht lesbar.")
            return
        }
        let defaults = UserDefaults.standard
        let started = Date()
        do {
            let summary: String
            if let endpoint = defaults.string(forKey: "DiktatSummaryEndpoint"),
               let model = defaults.string(forKey: "DiktatSummaryModel") {
                print("Modell: \(model)")
                summary = try await summarize(transcript, endpoint: endpoint, model: model)
            } else {
                print("Modell: Apple Intelligence (Kontext \(TextRewriter.isLocalAvailable ? "verf\u{00FC}gbar" : "fehlt"))")
                summary = try await MeetingSummarizer.summarize(transcript, engine: .automatic)
            }
            print(String(format: "Dauer: %.1f s\n", Date().timeIntervalSince(started)) + summary)
        } catch {
            print("FEHLER: \(error.localizedDescription)")
        }
    }

    /// The provider path of `MeetingSummarizer`, with the request sent directly.
    static func summarize(_ transcript: String, endpoint: String, model: String) async throws -> String {
        let isGerman = MeetingSummarizer.isGermanMeeting(transcript)
        var material = transcript
        var round = 0
        while material.count > 60_000, round < 3 {
            var notes: [String] = []
            for part in MeetingSummarizer.chunks(of: material, limit: 60_000) {
                notes.append(try await complete(part, instruction: isGerman ? MeetingSummarizer.partInstruction : MeetingSummarizer.englishPartInstruction, endpoint: endpoint, model: model))
            }
            material = notes.joined(separator: "\n\n")
            round += 1
        }
        let summary = try await complete(material, instruction: isGerman ? MeetingSummarizer.finalInstruction : MeetingSummarizer.englishFinalInstruction, endpoint: endpoint, model: model)
        return DecisionTodoFilter.filtered(InventedDeadlineFilter.filtered(MeetingSummarizer.cleaned(summary), transcript: transcript, transcriptIsGerman: isGerman))
    }

    private static func complete(_ text: String, instruction: String, endpoint: String, model: String) async throws -> String {
        guard let url = URL(string: endpoint + "/chat/completions") else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 600
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": model,
            "temperature": 0,
            "messages": [["role": "system", "content": instruction], ["role": "user", "content": text]],
        ])
        let (data, _) = try await URLSession.shared.data(for: request)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw NSError(domain: "SummaryCheck", code: 1, userInfo: [NSLocalizedDescriptionKey: String(data: data, encoding: .utf8) ?? "?"])
        }
        return content
    }
}

/// Live notes without a meeting: `-DiktatLiveNotesCheck mic.wav` (16 kHz 16-bit PCM, read
/// like the growing recording) and optionally `-DiktatLiveNotesSystem other.caf` (any
/// format, fed through the live buffer like the system sound). One update, then the
/// catch-up.
@MainActor
enum MacLiveNotesCheck {
    static func run(microphone: URL) async {
        print("Live-Notizen verf\u{00FC}gbar: \(LiveNotesController.isAvailable)")
        var buffer: LiveAudioBuffer?
        if let path = UserDefaults.standard.string(forKey: "DiktatLiveNotesSystem") {
            let systemBuffer = LiveAudioBuffer()
            do {
                let file = try AVAudioFile(forReading: URL(fileURLWithPath: path))
                while file.framePosition < file.length {
                    guard let chunk = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4_800) else { break }
                    try file.read(into: chunk)
                    systemBuffer.append(chunk)
                }
                buffer = systemBuffer
            } catch {
                print("FEHLER Systemspur: \(error.localizedDescription)")
            }
        }
        let live = LiveNotesController(
            microphoneURL: microphone,
            systemBuffer: buffer,
            language: "de",
            postProcessor: TranscriptPostProcessor(removeFillerWords: true, language: "de"),
            ownName: MeetingController.ownName
        )
        let started = Date()
        live.update()
        while live.isUpdating { try? await Task.sleep(for: .milliseconds(200)) }
        print(String(format: "Update nach %.1f s, Modell %@", Date().timeIntervalSince(started), live.modelName ?? "-"))
        if let problem = live.problem { print("PROBLEM: \(problem)") }
        print("--- Transkript ---\n\(live.transcriptForCheck)")
        print("--- Notizen ---\n\(live.notes)")
        let catchUpStart = Date()
        live.catchUpOnLastMinutes()
        while live.isCatchingUp { try? await Task.sleep(for: .milliseconds(200)) }
        print(String(format: "--- Was habe ich verpasst? (%.1f s) ---\n%@", Date().timeIntervalSince(catchUpStart), live.catchUp ?? "-"))
        #if arch(arm64)
        print("MLX-Speicher vor stop: \(LocalLanguageModel.memory().active / 1_000_000) MB")
        #endif
        // The meeting ends while "Was habe ich verpasst?" still runs: the model must go anyway.
        // `-DiktatLiveNotesRace NO` stops without it.
        if UserDefaults.standard.object(forKey: "DiktatLiveNotesRace") == nil || UserDefaults.standard.bool(forKey: "DiktatLiveNotesRace") {
            live.catchUpOnLastMinutes()
        }
        let stopping = Date()
        await live.stop()
        print(String(format: "stop() dauerte %.1f s", Date().timeIntervalSince(stopping)))
        print("Nach stop: fragt noch \(live.isCatchingUp ? "ja" : "nein")")
        #if arch(arm64)
        print("MLX-Speicher nach stop: \(LocalLanguageModel.memory().active / 1_000_000) MB")
        try? await Task.sleep(for: .seconds(5))
        print("MLX-Speicher 5 s sp\u{00E4}ter: \(LocalLanguageModel.memory().active / 1_000_000) MB")
        #endif
    }
}

/// Installs a local model like the settings do and prints the progress:
/// `-DiktatLocalModelInstall gemma-4-12b-it-4bit`.
@MainActor
enum MacLocalModelInstall {
    static func run(_ id: String) async {
        guard let variant = LocalModelVariant.all.first(where: { $0.id == id }) else {
            print("Unbekannt: \(id). Bekannt: \(LocalModelVariant.all.map(\.id).joined(separator: ", "))")
            return
        }
        let store = LocalModelStore.shared
        print("\(variant.name): \(variant.support()), Ordner \(LocalModelStore.folder(for: variant).path)")
        store.download(variant)
        let started = Date()
        var lastPrint = Date.distantPast
        while true {
            try? await Task.sleep(for: .milliseconds(500))
            switch store.state(of: variant) {
            case .downloading(let fraction):
                if Date().timeIntervalSince(lastPrint) > 5 {
                    print(String(format: "%.0f %%", fraction * 100))
                    lastPrint = Date()
                }
            case .installed:
                print(String(format: "Installiert nach %.0f s", Date().timeIntervalSince(started)))
                return
            case .failed(let message):
                print("FEHLER: \(message)")
                return
            case .notInstalled:
                print("Abgebrochen.")
                return
            }
        }
    }
}

/// Compares summaries of the latest stored meeting without showing its content here:
/// `-DiktatMeetingCompare /path/file.md` writes the summaries side by side into that
/// file and prints only figures, e.g. dates and numbers a summary names that the transcript
/// does not contain. `-DiktatSummaryEndpoint` and `-DiktatSummaryModels a,b` add
/// OpenAI-compatible models. Reads the stored meetings, never changes them.
@MainActor
enum MacMeetingCompare {
    static var output: URL? {
        UserDefaults.standard.string(forKey: "DiktatMeetingCompare").map { URL(fileURLWithPath: $0) }
    }

    static func run(_ output: URL) async {
        guard let meetings = MeetingStore.readWithoutRepair() else {
            print("FEHLER: Meetings nicht lesbar (Schl\u{00FC}sselbund?). Nichts ver\u{00E4}ndert.")
            return
        }
        guard let record = meetings.filter({ $0.status == .done }).max(by: { $0.createdAt < $1.createdAt }) else {
            print("FEHLER: kein ausgewertetes Meeting.")
            return
        }
        let transcript = record.transcriptText
        let words = transcript.split(whereSeparator: \.isWhitespace).count
        print("Meeting: \(MeetingNotifier.duration(record.duration)), \(record.speakers.count) Personen, \(words) W\u{00F6}rter, \(transcript.count) Zeichen")

        var variants: [(name: String, seconds: Double?, summary: String)] = []
        if let stored = record.summary { variants.append(("Beim Meeting erstellt (Apple Intelligence)", nil, stored)) }
        let started = Date()
        do {
            variants.append(("Apple Intelligence, neu", Date().timeIntervalSince(started), try await MeetingSummarizer.summarize(transcript, engine: .automatic)))
            variants[variants.count - 1].seconds = Date().timeIntervalSince(started)
        } catch {
            print("Apple Intelligence: FEHLER \(error.localizedDescription)")
        }
        #if arch(arm64)
        // The app's own path: the installed local model, as `MeetingController` uses it.
        if let variant = LocalModelStore.shared.preferredInstalled {
            let model = LocalLanguageModel(folder: LocalModelStore.folder(for: variant))
            let modelStart = Date()
            do {
                try await model.load()
                let backend = MeetingSummarizer.Backend(characterLimit: MeetingController.localModelCharacterLimit) { instruction, text in
                    try await model.complete(instruction: instruction, text: text, maxTokens: 1_500)
                }
                let summary = try await MeetingSummarizer.summarize(transcript, engine: .automatic, backend: backend)
                variants.append(("\(variant.name) in Diktat", Date().timeIntervalSince(modelStart), summary))
            } catch {
                print("\(variant.name): FEHLER \(error.localizedDescription)")
            }
            await model.unload()
        }
        #endif
        let defaults = UserDefaults.standard
        if let endpoint = defaults.string(forKey: "DiktatSummaryEndpoint") {
            for model in (defaults.string(forKey: "DiktatSummaryModels") ?? "").split(separator: ",").map(String.init) {
                let modelStart = Date()
                do {
                    let summary = try await MacSummaryCheck.summarize(transcript, endpoint: endpoint, model: model)
                    variants.append((model, Date().timeIntervalSince(modelStart), summary))
                } catch {
                    print("\(model): FEHLER \(error.localizedDescription.prefix(200))")
                }
            }
        }

        var document = "# Vergleich der Zusammenfassungen\n\n\(record.title), \(MeetingNotifier.duration(record.duration)), \(record.speakers.count) Personen\n"
        for variant in variants {
            let figures = Self.figures(variant.summary, transcript: transcript)
            let time = variant.seconds.map { String(format: "%.0f s", $0) } ?? "-"
            print("\(variant.name): \(time), \(figures.decisions) Entscheidungen, \(figures.todos) To-dos, \(figures.words) W\u{00F6}rter, nicht im Transkript: \(figures.unsupported.count) \(figures.unsupported.isEmpty ? "" : "(Art: " + figures.kinds + ")")")
            document += "\n---\n\n## \(variant.name)\n\nDauer \(time), \(figures.decisions) Entscheidungen, \(figures.todos) To-dos. Nicht im Transkript: \(figures.unsupported.isEmpty ? "nichts" : figures.unsupported.joined(separator: ", "))\n\n\(variant.summary)\n"
        }
        document += "\n---\n\n## Transkript\n\n" + transcript + "\n"
        do {
            try document.write(to: output, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: output.path)
            print("Gespeichert: \(output.path)")
        } catch {
            print("FEHLER beim Schreiben: \(error.localizedDescription)")
        }
    }

    /// Bullet counts and what the summary names that the transcript never says: numbers,
    /// weekdays, months and person labels. A rough sign of invented content.
    static func figures(_ summary: String, transcript: String) -> (decisions: Int, todos: Int, words: Int, unsupported: [String], kinds: String) {
        let lines = summary.components(separatedBy: .newlines).map { $0.replacingOccurrences(of: "*", with: "").trimmingCharacters(in: .whitespaces) }
        var section = ""
        var decisions = 0, todos = 0
        for line in lines {
            if line.lowercased().hasPrefix("entscheidungen") { section = "d"; continue }
            if line.lowercased().hasPrefix("to-dos") { section = "t"; continue }
            guard line.hasPrefix("- "), !line.lowercased().contains("keine") else { continue }
            if section == "d" { decisions += 1 } else if section == "t" { todos += 1 }
        }
        let haystack = transcript.lowercased()
        let digitsInTranscript = Set(transcript.split(whereSeparator: { !$0.isNumber }).map(String.init))
        let calendarWords = ["montag", "dienstag", "mittwoch", "donnerstag", "freitag", "samstag", "sonntag", "januar", "februar", "m\u{00E4}rz", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "dezember"]
        var unsupported: [String] = []
        var kinds = Set<String>()
        for token in summary.split(whereSeparator: { $0.isWhitespace || ",.;:()\"„“".contains($0) }).map(String.init) {
            let lower = token.lowercased()
            let digits = token.split(whereSeparator: { !$0.isNumber }).map(String.init)
            if !digits.isEmpty, digits.contains(where: { !digitsInTranscript.contains($0) }) {
                unsupported.append(token); kinds.insert("Zahl")
            } else if calendarWords.contains(lower), !haystack.contains(lower) {
                unsupported.append(token); kinds.insert("Datum")
            }
        }
        for match in summary.matches(of: /Person \d+/) where !transcript.contains(String(summary[match.range])) {
            unsupported.append(String(summary[match.range])); kinds.insert("Person")
        }
        return (decisions, todos, summary.split(whereSeparator: \.isWhitespace).count, Array(Set(unsupported)).sorted(), kinds.sorted().joined(separator: ", "))
    }
}

/// Local language model without the meeting UI: `-DiktatLocalLLMCheck /path/to/model`
/// loads an MLX model folder (e.g. Gemma 4), answers a short instruction on a text
/// (`-DiktatLocalLLMInput file.txt`, otherwise a built-in example;
/// `-DiktatLocalLLMInstruction`, `-DiktatLocalLLMMaxTokens`) at temperature 0, prints
/// load time, speed, memory and the answer, unloads and quits. No keychain, no network.
@MainActor
enum MacLocalLLMCheck {
    static var folder: URL? {
        UserDefaults.standard.string(forKey: "DiktatLocalLLMCheck").map { URL(fileURLWithPath: $0) }
    }

    static func run(_ folder: URL) async {
        #if arch(arm64)
        let defaults = UserDefaults.standard
        var text = "Person 1: Wir verschieben den Launch der App um eine Woche, weil die Tests auf iOS noch fehlen.\n\nPerson 2: Einverstanden. Ich schreibe heute noch dem Kunden und kläre, ob das für ihn passt."
        if let path = defaults.string(forKey: "DiktatLocalLLMInput") {
            guard let file = try? String(contentsOfFile: path, encoding: .utf8) else {
                print("FEHLER: Eingabedatei nicht lesbar.")
                return
            }
            text = file
        }
        let instruction = defaults.string(forKey: "DiktatLocalLLMInstruction") ?? "Fasse in zwei S\u{00E4}tzen zusammen."
        let maxTokens = defaults.integer(forKey: "DiktatLocalLLMMaxTokens") > 0 ? defaults.integer(forKey: "DiktatLocalLLMMaxTokens") : 300
        print("Modell: \(folder.path)")
        print("Eingabe: \(text.count) Zeichen, Anweisung: \(instruction)")
        print("Speicher vorher: \(memoryLine())")

        let model = LocalLanguageModel(folder: folder)
        do {
            let started = Date()
            try await model.load()
            print(String(format: "Laden: %.1f s", Date().timeIntervalSince(started)) + ", Speicher: \(memoryLine())")
            print(try await model.compareChatFormats(instruction: instruction, text: text))

            // The first run includes compiling MLX's Metal kernels; the second shows the
            // steady speed and must give the same text at temperature 0.
            let answer = try await timedAnswer("Antwort", model, instruction, text, maxTokens)
            print("Speicher nach der Antwort: \(memoryLine())")
            let again = try await timedAnswer("Zweiter Lauf", model, instruction, text, maxTokens)
            print("Zweiter Lauf gleich: \(again == answer ? "ja" : "NEIN")")

            await model.unload()
            print("Speicher nach unload(): \(memoryLine())")
            // `-DiktatLocalLLMReload YES` loads and unloads once more, to tell a leak
            // (memory keeps growing) from memory the allocator keeps for reuse.
            if defaults.bool(forKey: "DiktatLocalLLMReload") {
                _ = try await timedAnswer("Nach Neuladen", model, instruction, text, maxTokens)
                await model.unload()
                print("Speicher nach zweitem unload(): \(memoryLine())")
            }
            print("\n--- Antwort ---\n" + answer)
        } catch {
            print("FEHLER: \(error.localizedDescription)")
        }
        #else
        print("Lokale Sprachmodelle laufen nur auf Apple Silicon.")
        #endif
    }

    #if arch(arm64)
    private static func timedAnswer(
        _ label: String, _ model: LocalLanguageModel, _ instruction: String, _ text: String, _ maxTokens: Int
    ) async throws -> String {
        let started = Date()
        let answer = try await model.complete(instruction: instruction, text: text, maxTokens: maxTokens)
        let seconds = Date().timeIntervalSince(started)
        if let figures = await model.lastStatistics {
            print(String(
                format: "%@: %.1f s gesamt, Prompt %ld Tokens in %.2f s (%.0f Tokens/s), erzeugt %ld Tokens in %.2f s (%.1f Tokens/s)%@",
                label, seconds, figures.promptTokens, figures.promptSeconds, figures.promptTokensPerSecond,
                figures.generatedTokens, figures.generationSeconds, figures.tokensPerSecond,
                figures.stoppedAtTokenLimit ? ", am Token-Limit abgeschnitten" : ""
            ))
        }
        return answer
    }

    private static func memoryLine() -> String {
        let mlx = LocalLanguageModel.memory()
        return "Prozess \(gigabytes(physicalFootprint())), MLX aktiv \(gigabytes(mlx.active)), Puffer \(gigabytes(mlx.cache)), Spitze \(gigabytes(mlx.peak))"
    }

    private static func gigabytes(_ bytes: Int) -> String {
        String(format: "%.2f GB", Double(bytes) / 1_073_741_824)
    }

    /// What Activity Monitor shows as the app's memory, GPU buffers included.
    private static func physicalFootprint() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Int(info.phys_footprint) : 0
    }
    #endif
}

/// Microphone into a file, optionally with Apple's voice processing (echo cancellation).
final class MicrophoneCheckRecorder {
    private let engine = AVAudioEngine()
    private var file: AVAudioFile?
    private(set) var peak: Float = 0
    private(set) var format: AVAudioFormat?

    func start(writingTo url: URL, voiceProcessing: Bool) throws {
        let input = engine.inputNode
        if voiceProcessing {
            try input.setVoiceProcessingEnabled(true)
            // Voice processing lowers other audio by default, which would also lower the call.
            input.voiceProcessingOtherAudioDuckingConfiguration = .init(enableAdvancedDucking: false, duckingLevel: .min)
        }
        let format = input.outputFormat(forBus: 0)
        self.format = format
        file = try AVAudioFile(forWriting: url, settings: format.settings, commonFormat: format.commonFormat, interleaved: format.isInterleaved)
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            if let samples = buffer.floatChannelData?[0] {
                for index in 0..<Int(buffer.frameLength) { self.peak = max(self.peak, abs(samples[index])) }
            }
            try? self.file?.write(from: buffer)
        }
        engine.prepare()
        try engine.start()
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        file = nil
    }
}

@MainActor
enum MacSnapshots {
    static var folder: URL? {
        UserDefaults.standard.string(forKey: "DiktatSnapshotDir").map { URL(fileURLWithPath: $0) }
    }

    static func render(appState: AppState, to folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // As on a set-up Mac: the unsigned snapshot binary has no Accessibility grant.
        appState.accessibilityPermissionGranted = true
        for (mode, name) in [("light", NSAppearance.Name.aqua), ("dark", NSAppearance.Name.darkAqua)] {
            let appearance = NSAppearance(named: name)
            NSApp.appearance = appearance

            for (page, label) in [(PopoverPage.main, "main"), (.onboarding, "onboarding"), (.history, "history"), (.whatsNew, "whatsnew")] {
                appState.page = page
                capture(MenuBarView(appState: appState), appearance: appearance, to: folder.appendingPathComponent("\(mode)-\(label).png"))
            }
            // The setup assistant as on a Mac that has nothing set up yet.
            SetupAssistantView.debugShowsFreshMac = true
            appState.page = .onboarding
            capture(MenuBarView(appState: appState), appearance: appearance, to: folder.appendingPathComponent("\(mode)-onboarding-fresh.png"))
            SetupAssistantView.debugShowsFreshMac = false
            renderMeetingPages(appState: appState, appearance: appearance, mode: mode, to: folder)
            for pane in SettingsPane.allCases {
                SettingsContentView.debugInitialPane = pane
                appState.page = .settings
                capture(MenuBarView(appState: appState), appearance: appearance, to: folder.appendingPathComponent("\(mode)-popover-settings-\(pane.rawValue).png"))
                let view = SettingsContentView(appState: appState)
                    .frame(width: MenuBarView.width, height: 1400, alignment: .top)
                    .background(DiktatTheme.page)
                capture(view, appearance: appearance, to: folder.appendingPathComponent("\(mode)-settings-\(pane.rawValue).png"))
            }
            for page in MainWindowPage.allCases {
                appState.mainWindowPage = page
                let view = MainWindowView(appState: appState).frame(width: 1040, height: 700)
                capture(view, appearance: appearance, to: folder.appendingPathComponent("\(mode)-window-\(page.rawValue).png"))
            }
            // The start page at the smallest window size (spec OBF-01-RF09).
            appState.mainWindowPage = .start
            capture(
                MainWindowView(appState: appState).frame(width: 880, height: 580),
                appearance: appearance, to: folder.appendingPathComponent("\(mode)-window-start-small.png")
            )
            MainStartPage.debugShowsRowActions = true
            // The same with the actions of the rows shown, as with the pointer on a row (OBF-01-AK16).
            appState.mainWindowPage = .start
            capture(
                MainWindowView(appState: appState).frame(width: 880, height: 580),
                appearance: appearance, to: folder.appendingPathComponent("\(mode)-window-start-small-actions.png")
            )
            MainStartPage.debugShowsRowActions = false
            // An earlier audio file opened again, in the window and in the popover.
            if let earlier = appState.audioFiles.entries.first {
                appState.audioFile.open(earlier)
                appState.mainWindowPage = .audioFile
                let window = MainWindowView(appState: appState).frame(width: 1040, height: 700)
                capture(window, appearance: appearance, to: folder.appendingPathComponent("\(mode)-window-audioFile-open.png"))
                appState.page = .audioFile
                capture(MenuBarView(appState: appState), appearance: appearance, to: folder.appendingPathComponent("\(mode)-audiofile.png"))
                appState.audioFile.reset()
            }
            let speaking: [Float] = [0.1, 0.25, 0.5, 0.72, 0.4, 0.62, 0.88, 0.5, 0.3, 0.45, 0.2]
            let pillStates: [(MenuBarStatus, String)] = [
                (.recording(.tapTalk), "recording-hint"), (.recording(.tapTalk), "recording"), (.recording(.tapTalk), "recording-quiet"),
                (.recording(.tapTalk), "recording-nosignal"), (.processing(.tapTalk), "processing"), (.success(.tapTalk), "success"),
                (.copied(.tapTalk), "copied"),
            ]
            for (status, label) in pillStates {
                let model = RecordingIndicatorModel()
                model.status = status
                model.microphoneName = "MacBook Pro-Mikrofon"
                model.showsHint = label == "recording-hint"
                model.noSignal = label.hasSuffix("nosignal")
                model.preview(levels: label == "recording-quiet" || label.hasSuffix("nosignal") ? Array(repeating: 0, count: RecordingPill.barCount) : speaking)
                let pill = RecordingPill(model: model, appState: appState) {}
                    .frame(width: RecordingPill.panelSize.width, height: RecordingPill.panelSize.height)
                    .padding(20)
                    .background(DiktatTheme.page)
                capture(pill, appearance: appearance, to: folder.appendingPathComponent("\(mode)-pill-\(label).png"))
            }
            // A meeting running for 12:34 minutes.
            appState.meeting.preview(.recording(startedAt: Date().addingTimeInterval(-754)))
            let meetingModel = RecordingIndicatorModel()
            meetingModel.status = .meeting
            let meetingPill = RecordingPill(model: meetingModel, appState: appState) {}
                .frame(width: RecordingPill.panelSize.width, height: RecordingPill.panelSize.height)
                .padding(20)
                .background(DiktatTheme.page)
            capture(meetingPill, appearance: appearance, to: folder.appendingPathComponent("\(mode)-pill-meeting.png"))
            // The same meeting with a silent microphone: the pill warns instead of counting.
            appState.meeting.preview(.recording(startedAt: Date().addingTimeInterval(-754)), problem: .microphoneSilent)
            capture(meetingPill, appearance: appearance, to: folder.appendingPathComponent("\(mode)-pill-meeting-problem.png"))
            appState.meeting.preview(.idle)
        }
        appState.page = .main
        // The short menu as text: its lines as the real menu would show them for this state.
        let menu = CompactMenuController(appState: appState) { _ in }
        try? menu.debugDescription().write(to: folder.appendingPathComponent("compact-menu.txt"), atomically: true, encoding: .utf8)
    }

    private static func renderMeetingPages(appState: AppState, appearance: NSAppearance?, mode: String, to folder: URL) {
        let meeting = appState.meeting
        if meeting.store.meetings.isEmpty {
            meeting.store.upsert(sampleMeeting)
        }
        let phases: [(MeetingController.Phase, String)] = [
            (.idle, "start"),
            (.recording(startedAt: Date().addingTimeInterval(-754)), "recording"),
            (.processing("Stimmen werden erkannt ..."), "processing"),
            (.showing(sampleMeeting.id), "result"),
        ]
        appState.page = .meeting
        // A recording with a problem: the banner has to stand out.
        meeting.preview(.recording(startedAt: Date().addingTimeInterval(-754)), problem: .microphoneSilent, microphone: "MacBook Pro-Mikrofon")
        capture(MenuBarView(appState: appState), appearance: appearance, to: folder.appendingPathComponent("\(mode)-meeting-recording-problem.png"))
        for (phase, label) in phases {
            meeting.preview(phase, microphone: label == "recording" ? "MacBook Pro-Mikrofon" : nil)
            capture(MenuBarView(appState: appState), appearance: appearance, to: folder.appendingPathComponent("\(mode)-meeting-\(label).png"))
            // The whole result, beyond the popover height.
            if case .showing = phase {
                let full = MeetingView(appState: appState, height: 1100)
                    .frame(width: MenuBarView.width)
                    .background(DiktatTheme.page)
                capture(full, appearance: appearance, to: folder.appendingPathComponent("\(mode)-meeting-result-full.png"))
                // Naming a person, with the tick that makes it a known voice.
                let renaming = MeetingView(appState: appState, height: 1100, previewRenaming: 1)
                    .frame(width: MenuBarView.width)
                    .background(DiktatTheme.page)
                capture(renaming, appearance: appearance, to: folder.appendingPathComponent("\(mode)-meeting-result-rename.png"))
                // In the window, where "Alle Meetings" leads back to the list.
                appState.mainWindowPage = .meetings
                let window = MainWindowView(appState: appState).frame(width: 1040, height: 700)
                capture(window, appearance: appearance, to: folder.appendingPathComponent("\(mode)-window-meeting-result.png"))
            }
        }
        meeting.preview(.idle)
    }

    private static let sampleMeeting = MeetingRecord(
        id: VoiceprintStore.snapshotMeetingID,
        createdAt: Date(),
        title: MeetingRecord.title(startedAt: Date()),
        duration: 62,
        status: .done,
        turns: [
            MeetingTurn(speaker: 1, start: 0, text: "Kurzer Stand zum Workshop: Die Agenda steht, mir fehlt nur noch der Raum."),
            MeetingTurn(speaker: 2, start: 14, text: "Den Raum buche ich. Sollen wir online oder im B\u{00FC}ro machen?"),
            MeetingTurn(speaker: 3, start: 31, text: "Lieber online, dann kann das Team aus Hamburg dabei sein."),
            MeetingTurn(speaker: 1, start: 45, text: "Gut, dann online. Ich schicke die Einladung bis Freitag."),
        ],
        speakerNames: [3: "Anna"],
        summary: """
        Zusammenfassung
        Der Workshop findet online statt, damit auch das Team aus Hamburg teilnehmen kann. Die Agenda steht.

        Entscheidungen
        - Der Workshop findet online statt

        To-dos
        - Person 1: Einladung schicken (bis Freitag)
        - Person 2: Raum buchen
        """
    )

    private static func capture<V: View>(_ view: V, appearance: NSAppearance?, to url: URL) {
        let hosting = NSHostingView(rootView: view)
        hosting.appearance = appearance
        let size = hosting.fittingSize
        hosting.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: hosting.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = appearance
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        if let bitmap = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) {
            hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?.write(to: url)
        }
        window.isReleasedWhenClosed = false
        window.contentView = nil
        window.close()
    }
}
#endif


#if DEBUG
/// Design check for the dictation text: prints what Whisper returns per segment, with times and how much of
/// each segment is loud enough to be speech. `-DiktatTranscribeCheck file.wav`; nothing is pasted or saved.
enum MacTranscribeCheck {
    static func run(_ file: URL) async {
        do {
            let model = LocalTranscriptionService.resolvedModelName(UserDefaults.standard.string(forKey: "DiktatCheckModel") ?? "openai_whisper-large-v3-v20240930_turbo_632MB")
            let pipeline = try await LocalTranscriptionService.shared.pipeline(modelName: model)
            let padded = AudioPadding.paddedCopy(of: file)
            let url = padded ?? file
            let samples = try AudioProcessor.loadAudioAsFloatArray(fromPath: url.path)
            print("samples: \(samples.count) (\(Double(samples.count) / 16_000) s), voiced: \(HallucinationFilter.voicedSeconds(samples)) s, model \(model)")
            // `-DiktatLanguageProbe YES`: what the model takes each half minute for, and stop.
            if UserDefaults.standard.bool(forKey: "DiktatLanguageProbe") {
                var start = 0
                while start < samples.count {
                    let window = Array(samples[start..<min(samples.count, start + 30 * 16_000)])
                    if let detected = try? await pipeline.detectLangauge(audioArray: window) {
                        let top = detected.langProbs.sorted { $0.value > $1.value }.prefix(4).map { "\($0.key) \(String(format: "%.2f", $0.value))" }
                        print("PROBE \(start / 16_000) s: \(detected.language) | \(detected.langProbs.count) entries | \(top.joined(separator: ", "))")
                    }
                    start += 30 * 16_000
                }
                return
            }
            let options = DecodingOptions(task: .transcribe, language: nil, detectLanguage: true)
            let results = try await pipeline.transcribe(audioArray: samples, decodeOptions: options)
            for result in results {
                print("language: \(result.language)")
                for segment in result.segments {
                    let from = max(0, Int(Double(segment.start) * 16_000)), to = min(samples.count, Int(Double(segment.end) * 16_000))
                    let voiced = to > from ? HallucinationFilter.voicedSeconds(Array(samples[from..<to])) : 0
                    print(String(format: "[%.2f-%.2f] voiced %.2f s  %@", segment.start, segment.end, voiced, segment.text))
                }
            }
            // `-DiktatCheckLanguage de` fixes the language, as the setting "Diktiersprache" does.
            let language = UserDefaults.standard.string(forKey: "DiktatCheckLanguage")
            let started = Date()
            let final = try await WhisperDictation.transcribe(pipeline, audioPath: url.path, language: language)
            print(String(format: "SECONDS: %.1f for %.1f s of audio", Date().timeIntervalSince(started), Double(samples.count) / 16_000))
            print("FINAL: \(final)")
            if let padded { try? FileManager.default.removeItem(at: padded) }
        } catch {
            print("check failed: \(error)")
        }
    }
}
#endif

#if DEBUG
/// Checks that a meeting's microphone capture survives a change of the audio setup:
/// `-DiktatMicRestartCheck /path/out.wav` records nine seconds and stops the engine behind the
/// capture's back after three and after six, as a monitor being connected does. The file must
/// still be about nine seconds long.
enum MacMicRestartCheck {
    @MainActor
    static func run(writingTo url: URL) async {
        try? FileManager.default.removeItem(at: url)
        let capture = EngineCapture()
        var changes: [String] = []
        capture.onDeviceChange = { error in changes.append(error.map { "lost: \($0.localizedDescription)" } ?? "recording again") }
        do {
            try capture.start(
                device: AudioInputDevices.preferredDeviceID(), writingTo: url,
                settings: EngineCapture.meetingSettings, survivingDeviceChanges: true
            )
        } catch {
            return print("Could not start: \(error.localizedDescription)")
        }
        print("Microphone: \(AudioInputDevices.activeDevice()?.name ?? "?")")
        let started = Date()
        for second in 1...9 {
            try? await Task.sleep(for: .seconds(1))
            if second == 3 || second == 6 {
                capture.simulateDeviceLoss()
                print("\(second) s: engine stopped behind the capture's back")
            }
        }
        let wall = Date().timeIntervalSince(started)
        let recorded = capture.duration
        let peak = capture.peakPowerDB
        capture.stop()
        let file = try? AVAudioFile(forReading: url)
        let seconds = file.map { Double($0.length) / $0.fileFormat.sampleRate } ?? 0
        print("Restarts: \(capture.restarts), reports: \(changes)")
        print(String(format: "Clock %.1f s, capture says %.1f s, file holds %.1f s, peak %.0f dB", wall, recorded, seconds, peak))
    }
}

/// Checks the Mac-sound path on its own: asks the permission system, listens with the level test
/// while `afplay` plays a file, and says what arrived. `-DiktatSystemSoundCheck file.wav`.
enum MacSystemSoundCheck {
    @MainActor
    static func run(playing file: URL) async {
        print("Permission before: \(SystemAudioPermission.status), raw answer \(String(describing: SystemAudioPermission.rawAnswer))")
        guard #available(macOS 14.2, *) else { return print("macOS too old") }
        if SystemAudioPermission.status == .notDetermined {
            print("Asking macOS ...")
            let granted = await withCheckedContinuation { continuation in
                SystemAudioPermission.request { continuation.resume(returning: $0) }
            }
            print("Answer: \(granted), status now: \(SystemAudioPermission.status)")
        }
        let test = SystemSoundTest()
        test.start()
        if let problem = test.problem { return print("Test could not start: \(problem)") }
        let player = Process()
        player.executableURL = URL(fileURLWithPath: "/usr/bin/afplay")
        player.arguments = [file.path]
        try? player.run()
        var maxLevel: Float = 0
        var heardSound = false
        let started = Date()
        while Date().timeIntervalSince(started) < 6 {
            try? await Task.sleep(for: .milliseconds(200))
            maxLevel = max(maxLevel, test.level)
            heardSound = heardSound || test.isHearingSound
        }
        player.terminate()
        test.stop()
        print("Max level: \(maxLevel), heard sound: \(heardSound)")
        print("Permission after: \(SystemAudioPermission.status)")
    }
}
#endif
