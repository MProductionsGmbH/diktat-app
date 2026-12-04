import SwiftUI
import Observation
import AppKit
import ApplicationServices

enum PopoverPage: Equatable {
    case main
    case onboarding
    case settings
    case workflow
    case history
    case audioFile
    case meeting
    case whatsNew
}

@Observable
@MainActor
final class AppState {
    private static let pasteRetryInitialAttempts = 22
    var activeWorkflow: (any Workflow)?
    var page: PopoverPage = .main
    /// The page of the main window; the window itself is owned by the app delegate.
    var mainWindowPage: MainWindowPage = .start
    var onOpenMainWindow: ((MainWindowPage?) -> Void)?
    var isPopoverShown = false
    var menuBarStatus: MenuBarStatus = .idle {
        didSet {
            guard oldValue != menuBarStatus else { return }
            publishMenuBarStatus()
        }
    }

    /// While a meeting records, the resting menu bar icon shows that instead of idle.
    func publishMenuBarStatus() {
        onMenuBarStatusChange?(menuBarStatus == .idle && meeting.isRecording ? .meeting : menuBarStatus)
    }
    var accessibilityPermissionGranted = false
    var microphoneDenied = false
    /// No microphone or a very quiet one, checked when the menu opens.
    var microphoneIssue: MicrophoneCheck.Issue?
    var localModelDownloadProgress: Double?
    var localModelDownloadStatusText: String?
    var localModelDownloadErrorText: String?
    var onMenuBarStatusChange: ((MenuBarStatus) -> Void)?
    /// Tells the status item whether to show the "new" dot.
    var onWhatsNewChange: ((Bool) -> Void)?
    /// A running meeting got a problem or lost it; the menu bar symbol shows it.
    var onMeetingProblemChange: ((MeetingProblem?) -> Void)?
    private var whatsNewTask: Task<Void, Never>?
    private var activeLaunchSource: WorkflowLaunchSource = .manual
    private var activePasteTarget: PasteTarget?
    /// The field in focus when the recording ended; text goes there or, if the focus moved on
    /// while the dictation was processed, to the clipboard.
    private var targetField: Task<FocusedFieldReader.FocusSpot?, Never>?
    /// The last text an AI mode inserted, with what was said, for "Wortgenau statt KI-Text".
    private(set) var lastInsertion: LastInsertion?
    /// Shown on the main page after "Wortgenau statt KI-Text" could not replace in place.
    var lastInsertionNotice: String?
    /// Why the last dictation started by shortcut or from the short menu failed. Nothing opens for
    /// it; the menu and the start page say so until the next dictation (spec OBF-01-AK11).
    var lastDictationFailure: String?
    /// The mode a shortcut asked for while it could not run; the start page says what it needs
    /// (spec OBF-01-RF02).
    var unavailableMode: WorkflowType?
    /// The running dictation was started with "Diktat starten" in the short menu, so no key is
    /// held for it: the shortcut then ends it, also in the mode "Halten" (spec OBF-01-AK07).
    var dictationStartedFromMenu = false
    private var lastPopoverPasteTarget: PasteTarget?
    /// The field the active dictation goes into, read when it started.
    private var activeField: FocusedField?
    private var fieldReadTask: Task<Void, Never>?
    private let audioMuter = SystemAudioMuter()
    private var menuBarStatusResetTask: Task<Void, Never>?
    private var workflowCleanupTask: Task<Void, Never>?

    // Persisted settings
    var appSettings: AppSettings {
        didSet {
            SwissSpelling.isEnabled = appSettings.swissSpelling
            saveSettings()
            prewarmLocalTranscriptionIfNeeded()
            if oldValue.customHotkeys != appSettings.customHotkeys {
                hotkeyService.updateCustomHotkeys(appSettings.resolvedCustomHotkeys)
            }
            if oldValue.fnAloneStartsDictation != appSettings.fnAloneStartsDictation
                || oldValue.hotkeyMode != appSettings.hotkeyMode {
                applyFnAloneSetting()
            }
            if oldValue.selectedLocalTranscriptionModelName != appSettings.selectedLocalTranscriptionModelName {
                MeetingTranscriber.preferredModelName = appSettings.selectedLocalTranscriptionModelName
            }
            if oldValue.microphoneUID != appSettings.microphoneUID {
                AudioInputDevices.preferredUID = appSettings.microphoneUID
                microphoneIssue = MicrophoneCheck.issue
            }
            if oldValue.historyRetention != appSettings.historyRetention {
                history.updateRetention(appSettings.historyRetention)
                audioFiles.setEnabled(appSettings.historyRetention != .off)
            }
            if oldValue.showsRecordingIndicator != appSettings.showsRecordingIndicator
                || oldValue.pillPosition != appSettings.pillPosition {
                onRecordingIndicatorSettingChange?()
            }
        }
    }
    /// Lets the recording pill react at once when its setting changes.
    var onRecordingIndicatorSettingChange: (() -> Void)?
    var transcriptionSettings: TranscriptionSettings {
        didSet { saveSettings() }
    }
    var textImprovementSettings: TextImprovementSettings {
        didSet { saveSettings() }
    }
    var dampfAblassenSettings: DampfAblassenSettings {
        didSet { saveSettings() }
    }
    var emojiTextSettings: EmojiTextSettings {
        didSet { saveSettings() }
    }

    // Hotkeys
    let hotkeyService = HotkeyService()
    let appUpdateService = AppUpdateService()
    let history: TranscriptHistoryStore
    /// The texts of transcribed audio files, listed on the page "Audiodatei".
    let audioFiles: AudioFileHistoryStore
    let audioFile = AudioFileController()
    let callDetector = CallDetector()
    /// The voices Diktat knows across meetings, see the settings tab "Meetings".
    let voiceprints = VoiceprintStore(persistent: !AppState.isToolRun)
    @ObservationIgnored private(set) lazy var meeting = MeetingController(
        store: MeetingStore(persistent: !Self.isToolRun), voices: voiceprints
    ) { [unowned self] in
        MeetingController.Settings(
            language: self.transcriptionSettings.language,
            postProcessor: self.postProcessor,
            summarizes: self.appSettings.summarizesMeetings,
            prefersServerOnThisMac: self.appSettings.rewriteEngine == .provider,
            recognisesVoices: self.appSettings.recognisesVoices
        )
    }

    // Computed
    /// Ready once a local speech model is installed; transcription always runs on this Mac.
    var isConfigured: Bool {
        !LocalTranscriptionService.installedModels().isEmpty
    }

    /// The provider connected with the user's own API key, nil for on-device only.
    var aiProvider: AIProviderConfig? = AIProviderStore.config {
        didSet {
            AIProviderStore.config = aiProvider
            // A key saved for one server of "Eigene Adresse" is not sent to another one.
            if aiProvider?.movesCustomServer(from: oldValue) == true, APIKeyStore.key(for: .custom) != nil {
                APIKeyStore.delete(for: .custom)
                aiKeyRevision += 1
            }
        }
    }
    /// Bumped when a key is saved or removed; the Keychain itself is not observable.
    var aiKeyRevision = 0

    var isAIProviderReady: Bool {
        _ = aiKeyRevision
        _ = aiProvider
        return AIProviderStore.isConfigured
    }

    /// Name of the provider that AI modes use right now, nil when everything stays on this Mac.
    var providerInUse: String? {
        _ = aiKeyRevision
        guard !TextRewriter.runsLocally(engine: appSettings.rewriteEngine), isAIProviderReady else { return nil }
        return aiProvider?.provider.displayName
    }

    /// KI-Schreibstil, WTF and :-) can run: on this Mac (Apple Intelligence) or via the provider.
    var canRewrite: Bool {
        _ = aiKeyRevision
        _ = aiProvider
        return TextRewriter.canRewrite(engine: appSettings.rewriteEngine)
    }
    /// The setup assistant opens until it is finished or put off with "Später". Granting a
    /// permission closes the popover, so showing it once is not enough.
    var shouldShowOnboarding: Bool {
        (!appSettings.hasSeenOnboarding || keepsSetupAssistantOpen) && !isSetupComplete
    }

    /// Microphone, Accessibility and the selected speech model: what dictation needs.
    var isSetupComplete: Bool {
        selectedLocalModelIsInstalled && accessibilityPermissionGranted && MicrophonePermission.isAuthorized
    }

    /// Opened again from the "Einrichtung starten" card: it comes back like on the first
    /// run until it is done or closed.
    var keepsSetupAssistantOpen = false

    /// A click on the menu bar symbol shows the short menu. The setup assistant still opens in
    /// the window of the menu bar, in both views (spec OBF-01-RF01).
    var usesCompactMenu: Bool {
        appSettings.menuBarStyle == .compact && !shouldShowOnboarding
    }
    /// "Bedienungshilfen öffnen" was pressed; the assistant then offers the reset for a stale
    /// grant. Kept here because the assistant's view goes when System Settings closes the popover.
    var hasRequestedAccessibility = false


    var currentPhase: WorkflowPhase {
        activeWorkflow?.phase ?? .idle
    }

    /// Snapshot runs and meeting checks (debug tools): no keychain, no model loading, no
    /// settings changes.
    static var isToolRun: Bool {
        #if DEBUG
        UserDefaults.standard.string(forKey: "DiktatSnapshotDir") != nil
            || UserDefaults.standard.string(forKey: "DiktatMeetingCheck") != nil
            || UserDefaults.standard.string(forKey: "DiktatVoiceCheck") != nil
            || UserDefaults.standard.string(forKey: "DiktatSystemSoundCheck") != nil
            || UserDefaults.standard.string(forKey: "DiktatMicRestartCheck") != nil
        #else
        false
        #endif
    }

    init() {
        let loadedAppSettings = Self.loadAppSettings()
        self.appSettings = loadedAppSettings
        AudioInputDevices.preferredUID = loadedAppSettings.microphoneUID
        MeetingTranscriber.preferredModelName = loadedAppSettings.selectedLocalTranscriptionModelName
        SwissSpelling.isEnabled = loadedAppSettings.swissSpelling
        self.transcriptionSettings = Self.loadTranscriptionSettings()
        self.textImprovementSettings = Self.loadTextImprovementSettings()
        self.dampfAblassenSettings = Self.loadDampfAblassenSettings()
        self.emojiTextSettings = Self.loadEmojiTextSettings()
        self.history = TranscriptHistoryStore(retention: loadedAppSettings.historyRetention)
        self.audioFiles = AudioFileHistoryStore(isEnabled: loadedAppSettings.historyRetention != .off)
        if Self.isToolRun { return }
        meeting.onPhaseChange = { [unowned self] in self.publishMenuBarStatus() }
        meeting.onProblemChange = { [unowned self] problem in
            self.onMeetingProblemChange?(problem)
            if let problem {
                MeetingNotifier.problem(problem)
            } else {
                MeetingNotifier.problemSolved()
            }
        }
        meeting.onEvaluationEnd = { [unowned self] result in
            // With the menu open the result is on screen already.
            guard !self.isPopoverShown else { return }
            switch result {
            case .success(let record): MeetingNotifier.finished(record)
            case .failure(let failure): MeetingNotifier.failed(failure.message)
            }
        }
        callDetector.onCall = { [unowned self] app in
            guard self.appSettings.suggestsMeetingOnCall, !self.meeting.isRecording, !self.meeting.isProcessing else { return }
            MeetingNotifier.suggestRecording(app: app)
        }
        callDetector.start()
        hotkeyService.updateCustomHotkeys(appSettings.resolvedCustomHotkeys)
        applyFnAloneSetting()
        refreshAccessibilityPermission()
        migrateToSetupAssistant()
        KeychainService.removeLegacyServerCredentials()
        AudioRecorder.removeLeftoverRecordings()
        preferParakeetIfNothingInstalled()
        autoSelectFastLocalModelIfNeeded()
        prewarmLocalTranscriptionIfNeeded()
        upgradeParakeetIfNeeded()
    }

    // MARK: - Custom Display Names

    func displayName(for type: WorkflowType) -> String {
        switch type {
        case .textImprover:
            let name = textImprovementSettings.customName.trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? type.displayName : name
        case .dampfAblassen:
            let name = dampfAblassenSettings.customName.trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? type.displayName : name
        case .emojiText:
            let name = emojiTextSettings.customName.trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? type.displayName : name
        default:
            return type.displayName
        }
    }

    func workflowSubtitle(for type: WorkflowType) -> String {
        switch type {
        case .tapTalk, .localTapTalk:
            let modelName = selectedLocalModelName
            return LocalTranscriptionService.isModelInstalled(modelName)
                ? String(localized: "Lokal: \(LocalTranscriptionModel.displayName(for: modelName)).")
                : String(localized: "Lokales Sprachmodell fehlt.")
        case .textImprover, .dampfAblassen, .emojiText:
            guard canRewrite else {
                return String(localized: "Braucht Apple Intelligence oder einen API-Key.")
            }
            return type.subtitle
        }
    }

    /// Badge label: the custom shortcut when set, otherwise the built-in fn shortcut.
    func hotkeyLabel(for type: WorkflowType) -> String {
        if type == .tapTalk, appSettings.customHotkey(for: type) == nil, appSettings.fnAloneStartsDictation {
            return "fn"
        }
        return appSettings.customHotkey(for: type)?.displayLabel ?? type.hotkeyLabel
    }

    private func applyFnAloneSetting() {
        hotkeyService.setFnAlone(
            appSettings.fnAloneStartsDictation ? .tapTalk : nil,
            tapStarts: appSettings.hotkeyMode == .toggle
        )
    }

    func setCustomHotkey(_ combo: KeyCombo?, for type: WorkflowType) {
        if let combo {
            // One shortcut can only trigger one workflow.
            for (rawValue, existing) in appSettings.customHotkeys where existing.keyCode == combo.keyCode
                && existing.modifiers == combo.modifiers && rawValue != type.rawValue {
                appSettings.customHotkeys.removeValue(forKey: rawValue)
            }
            appSettings.customHotkeys[type.rawValue] = combo
        } else {
            appSettings.customHotkeys.removeValue(forKey: type.rawValue)
        }
    }

    var postProcessor: TranscriptPostProcessor {
        TranscriptPostProcessor(
            customTerms: textImprovementSettings.customTerms,
            replacements: textImprovementSettings.replacements,
            correctCustomTerms: appSettings.correctCustomTermsEnabled,
            removeFillerWords: appSettings.removeFillerWordsEnabled,
            language: transcriptionSettings.language,
            isDictionaryWord: DictionaryWordChecker.isKnownWord
        )
    }

    /// The cleanup for a dictation in the given tone. The tone also steers the wording of the
    /// AI written-style level.
    func speechCleanup(tone: StyleTone) -> SpeechCleanup.Configuration {
        var style = textImprovementSettings
        style.tone = tone.rewriteTone
        return SpeechCleanup.Configuration(
            level: appSettings.speechCleanupLevel,
            engine: appSettings.rewriteEngine,
            protectedTerms: textImprovementSettings.protectedTerms,
            styleSettings: style,
            language: transcriptionSettings.language
        )
    }

    /// The context of the app the cursor was in before the menu opened.
    var styleContextOfLastTarget: StyleContext {
        StyleContext.context(bundleID: lastPopoverPasteTarget?.bundleIdentifier, host: nil)
    }

    /// Where the dictation goes: by the frontmost app, or by the website when it is a browser.
    func styleContextForFrontmostApp() -> StyleContext {
        guard let app = NSWorkspace.shared.frontmostApplication else { return .other }
        let bundleID = app.bundleIdentifier
        let host = FocusedFieldReader.isBrowser(bundleID)
            ? FocusedFieldReader.webHost(pid: app.processIdentifier, bundleID: bundleID)
            : nil
        return StyleContext.context(bundleID: bundleID, host: host)
    }

    var resolvedLocalModelName: String {
        LocalTranscriptionService.resolvedModelName(appSettings.selectedLocalTranscriptionModelName)
    }

    var selectedLocalModelDisplayName: String {
        LocalTranscriptionModel.displayName(for: selectedLocalModelName)
    }

    var selectedLocalModelName: String {
        let name = LocalTranscriptionService.normalizedModelName(appSettings.selectedLocalTranscriptionModelName)
        // A model with two builds is one entry in the list; resolve to the build this Mac uses.
        return LocalTranscriptionService.buildOnThisMac(for: name)
    }

    var selectedLocalModelIsInstalled: Bool {
        LocalTranscriptionService.isModelInstalled(selectedLocalModelName)
    }

    var isDownloadingLocalModel: Bool {
        localModelDownloadProgress != nil
    }

    var localModelDownloadButtonTitle: String {
        selectedLocalModelIsInstalled
            ? String(localized: "\(LocalTranscriptionModel.displayName(for: selectedLocalModelName)) ist installiert")
            : String(localized: "\(LocalTranscriptionModel.displayName(for: selectedLocalModelName)) installieren")
    }

    // MARK: - Workflow Management

    func startWorkflow(_ type: WorkflowType, source: WorkflowLaunchSource = .manual) {
        guard isWorkflowAvailable(type) else {
            if source == .manual {
                page = .settings
            }
            return
        }

        // A dictation still running is given up: its text could only land with the target of
        // the new one. (The shortcuts do not get here while one is being transcribed.)
        if let previous = activeWorkflow {
            activeWorkflow = nil
            previous.reset()
        }
        menuBarStatusResetTask?.cancel()
        workflowCleanupTask?.cancel()
        activeLaunchSource = source
        activePasteTarget = capturePasteTarget(for: source)
        targetField = nil
        // A new dictation makes the offer for the previous one stale.
        lastInsertion = nil
        lastDictationFailure = nil
        unavailableMode = nil
        dictationStartedFromMenu = false
        readActiveField()

        let tone = appSettings.styleSettings.tone(for: styleContextForFrontmostApp())

        switch type {
        case .tapTalk:
            let workflow = TranscriptionWorkflow(
                language: transcriptionSettings.language,
                localModelName: selectedLocalModelName,
                postProcessor: postProcessor,
                cleanup: speechCleanup(tone: tone),
                tone: tone
            )
            configureWorkflowHandlers(workflow)
            activeWorkflow = workflow
            workflow.start()

        case .localTapTalk:
            let workflow = TranscriptionWorkflow(
                type: .localTapTalk,
                language: transcriptionSettings.language,
                localModelName: selectedLocalModelName,
                postProcessor: postProcessor,
                cleanup: speechCleanup(tone: tone),
                tone: tone
            )
            configureWorkflowHandlers(workflow)
            activeWorkflow = workflow
            workflow.start()

        case .textImprover:
            let workflow = TextImprovementWorkflow(
                settings: textImprovementSettings,
                language: transcriptionSettings.language,
                localModelName: selectedLocalModelName,
                rewriteEngine: appSettings.rewriteEngine,
                postProcessor: postProcessor,
                fieldContext: fieldContextForAI
            )
            configureWorkflowHandlers(workflow)
            activeWorkflow = workflow
            workflow.start()

        case .dampfAblassen:
            let workflow = DampfAblassenWorkflow(
                settings: dampfAblassenSettings,
                language: transcriptionSettings.language,
                localModelName: selectedLocalModelName,
                rewriteEngine: appSettings.rewriteEngine,
                postProcessor: postProcessor,
                fieldContext: fieldContextForAI
            )
            configureWorkflowHandlers(workflow)
            activeWorkflow = workflow
            workflow.start()

        case .emojiText:
            let workflow = EmojiTextWorkflow(
                settings: emojiTextSettings,
                language: transcriptionSettings.language,
                localModelName: selectedLocalModelName,
                rewriteEngine: appSettings.rewriteEngine,
                postProcessor: postProcessor,
                fieldContext: fieldContextForAI
            )
            configureWorkflowHandlers(workflow)
            activeWorkflow = workflow
            workflow.start()
        }

        // An online meeting records the Mac's sound; muting it would cut the call out.
        if activeWorkflow?.isRecording == true, appSettings.playsStartSound {
            RecordingSound.playStart()
        }
        if appSettings.muteOutputWhileRecording, activeWorkflow?.isRecording == true, !meeting.isRecordingSystemAudio {
            // After the plop: a muted Mac would not play it.
            let delay: Duration = appSettings.playsStartSound ? .milliseconds(180) : .zero
            Task { [weak self] in
                try? await Task.sleep(for: delay)
                guard let self, self.activeWorkflow?.isRecording == true else { return }
                self.audioMuter.mute()
            }
        }
        warmUpLocalModel(for: type)
        page = source.presentsWorkflowPage ? .workflow : .main
    }

    /// A model server on this Mac loads its model on the first request and drops it after a
    /// pause; that made the user wait for seconds after speaking. Asked when the recording
    /// starts, it loads while the user speaks. Nothing of the dictation is sent, and a hosted
    /// provider or Apple Intelligence is never asked ahead.
    private func warmUpLocalModel(for type: WorkflowType) {
        guard !Self.isToolRun, activeWorkflow?.isRecording == true else { return }
        let usesLanguageModel: Bool
        switch type {
        case .tapTalk, .localTapTalk: usesLanguageModel = appSettings.speechCleanupLevel.usesLanguageModel
        case .textImprover, .dampfAblassen, .emojiText: usesLanguageModel = true
        }
        guard usesLanguageModel,
              !TextRewriter.runsLocally(engine: appSettings.rewriteEngine),
              AIProviderStore.isConfigured,
              let config = AIProviderStore.config else { return }
        Task.detached(priority: .utility) {
            await AIClient.warmUp(config: config)
        }
    }

    /// The mode a shortcut starts in the frontmost app. Only the Diktat shortcut
    /// follows "Modus je App"; the other shortcuts stay explicit. A website rule wins over
    /// the rule for its browser. A rule whose AI mode cannot run falls back to plain dictation.
    func modeForShortcut(_ type: WorkflowType, frontmostApp: NSRunningApplication?) -> WorkflowType {
        guard type == .tapTalk, let app = frontmostApp else { return type }

        if !appSettings.websiteModeRules.isEmpty,
           FocusedFieldReader.isBrowser(app.bundleIdentifier),
           let host = FocusedFieldReader.webHost(pid: app.processIdentifier, bundleID: app.bundleIdentifier),
           let rule = appSettings.websiteModeRules
               .filter({ WebsiteHost.matches(host, rule: $0.host) })
               .max(by: { $0.host.count < $1.host.count }),
           isWorkflowAvailable(rule.mode) {
            return rule.mode
        }

        if let rule = appSettings.appModeRules.first(where: { $0.bundleID == app.bundleIdentifier }),
           isWorkflowAvailable(rule.mode) {
            return rule.mode
        }
        return type
    }

    func isWorkflowAvailable(_ type: WorkflowType) -> Bool {
        switch type {
        case .tapTalk, .localTapTalk:
            return selectedLocalModelIsInstalled
        case .textImprover, .dampfAblassen, .emojiText:
            return selectedLocalModelIsInstalled && canRewrite
        }
    }

    /// Every way of ending a recording comes here (shortcut, Escape, pill, menu).
    func stopCurrentWorkflow() {
        guard let workflow = activeWorkflow else { return }
        if workflow.isRecording {
            noteTargetField()
            workflow.stop()
        } else if case .running = workflow.phase {
            // Stopping while it transcribes or rewrites is a cancel. The workflow alone would
            // go idle but stay active, and the menu bar and the pill kept showing "schreibt".
            resetCurrentWorkflow()
        } else {
            workflow.stop()
        }
    }

    /// The text goes into the field that has the focus when the recording ends, so clicking
    /// into the right field while still talking is fine; only a move during the processing
    /// sends the text to the clipboard.
    private func noteTargetField() {
        guard let target = activePasteTarget else {
            targetField = nil
            return
        }
        let pid = target.processIdentifier
        let bundleID = target.bundleIdentifier
        targetField = Task.detached(priority: .userInitiated) {
            FocusedFieldReader.focusSpot(pid: pid, bundleID: bundleID, textFieldOnly: true)
        }
    }

    /// Gives the Mac its sound back, e.g. when Diktat quits during a recording.
    func restoreAudioOutput() {
        audioMuter.restoreIfNeeded()
    }

    func resetCurrentWorkflow() {
        activeWorkflow?.reset()
        audioMuter.restoreIfNeeded()
        activeWorkflow = nil
        activePasteTarget = nil
        activeLaunchSource = .manual
        menuBarStatusResetTask?.cancel()
        workflowCleanupTask?.cancel()
        menuBarStatus = .idle
        page = .main
    }

    func installSelectedLocalModel() {
        guard !isDownloadingLocalModel else { return }

        let modelName = selectedLocalModelName
        localModelDownloadProgress = 0
        localModelDownloadStatusText = String(localized: "Download startet...")
        localModelDownloadErrorText = nil

        Task {
            do {
                _ = try await LocalTranscriptionService.shared.downloadAndInstall(
                    modelName: modelName
                ) { [weak self] progress in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        let clampedProgress = min(max(progress, 0), 1)
                        self.localModelDownloadProgress = clampedProgress
                        self.localModelDownloadStatusText = String(localized: "Download \(Int(clampedProgress * 100)) %")
                    }
                }

                appSettings.selectedLocalTranscriptionModelName = LocalTranscriptionService.normalizedModelName(modelName)
                localModelDownloadProgress = nil
                localModelDownloadStatusText = String(localized: "\(LocalTranscriptionModel.displayName(for: modelName)) ist installiert.")
                localModelDownloadErrorText = nil

                try? await LocalTranscriptionService.shared.prepare(modelName: modelName)
            } catch {
                localModelDownloadProgress = nil
                localModelDownloadStatusText = nil
                localModelDownloadErrorText = error.localizedDescription
            }
        }
    }

    func copyToClipboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    // MARK: - Auto-Paste

    /// Restores focus when needed, then pastes via Cmd+V.
    /// With `restoreClipboardAfterPaste` the previous clipboard comes back once the target app
    /// has read the text. Otherwise, or when pasting is impossible, the text stays on the clipboard.
    private func pasteAtCursor(_ text: String, target: PasteTarget? = nil) {
        if isPopoverShown {
            NotificationCenter.default.post(name: .dismissPopover, object: nil)
        }

        let trusted = AccessibilityPermissionService.isTrusted(promptIfNeeded: true)
        accessibilityPermissionGranted = trusted
        guard trusted else {
            copyToClipboard(text)
            menuBarStatus = .error(activeWorkflow?.type)
            return
        }

        attemptPasteTrusted(
            text: text,
            target: target,
            attemptsRemaining: Self.pasteRetryInitialAttempts
        )
    }

    // MARK: - History

    func pasteFromHistory(_ entry: TranscriptHistoryEntry) {
        pasteAtCursor(entry.text, target: lastPopoverPasteTarget)
    }

    /// Before the menu, the window of the menu bar or the main window shows: the app the text
    /// of "Einf\u{00FC}gen" goes to, and the state the notices are made of.
    func refreshBeforeShowing() {
        // With Diktat itself in front (its window is open) the app noted before stays the target.
        if let frontmost = captureCurrentFrontmostApp() {
            lastPopoverPasteTarget = frontmost
        }
        refreshNotices()
    }

    private func refreshNotices() {
        microphoneDenied = MicrophonePermission.isDenied
        microphoneIssue = MicrophoneCheck.issue
        noteSetupProgress()
        history.prune()
        audioFiles.prune()
    }

    func prepareForPopoverPresentation() {
        lastPopoverPasteTarget = captureCurrentFrontmostApp()
        refreshNotices()
        // A running file transcription or meeting comes before the assistant.
        let hasWorkInProgress = audioFile.isWorking || meeting.isRecording || meeting.isProcessing
        if let activeWorkflow, activeWorkflow.phase.isActive {
            page = .workflow
        } else if shouldShowOnboarding, !hasWorkInProgress {
            page = .onboarding
        } else if hasUnseenWhatsNew {
            page = .whatsNew
        } else if page == .workflow {
            page = .main
        } else if page == .onboarding {
            page = .main
        }
    }

    /// The meeting pill was clicked: the menu opens on the running meeting.
    func openMeeting() {
        if usesCompactMenu {
            onOpenMainWindow?(.meetings)
            return
        }
        NotificationCenter.default.post(name: .showPopover, object: nil)
        if activeWorkflow?.phase.isActive != true {
            page = .meeting
        }
    }

    /// "Los geht's" or "Später": the assistant does not open by itself again.
    func finishSetupAssistant() {
        markOnboardingSeen()
        keepsSetupAssistantOpen = false
        page = .main
    }

    /// From the "Einrichtung starten" card on the main page.
    func openSetupAssistant() {
        keepsSetupAssistantOpen = true
        page = .onboarding
    }

    /// A finished setup counts as seen however it was reached, so "What's new" works and the
    /// assistant does not return if a permission is withdrawn later.
    func noteSetupProgress() {
        guard isSetupComplete else { return }
        markOnboardingSeen()
        keepsSetupAssistantOpen = false
    }

    /// Macs set up before the assistant existed (a model is already there) never get it as a
    /// new install; their "What's new" stays as it is.
    private func migrateToSetupAssistant() {
        guard !appSettings.hasMigratedToSetupAssistant else { return }
        appSettings.hasMigratedToSetupAssistant = true
        if isConfigured, !appSettings.hasSeenOnboarding {
            appSettings.hasSeenOnboarding = true
        }
    }

    func markOnboardingSeen() {
        guard !appSettings.hasSeenOnboarding else { return }
        appSettings.hasSeenOnboarding = true
        // New installs get the onboarding, not the release note on top.
        markWhatsNewSeen()
    }

    // MARK: - What's new

    var hasUnseenWhatsNew: Bool {
        appSettings.hasSeenOnboarding && appSettings.lastSeenWhatsNewVersion != WhatsNew.version
    }

    func markWhatsNewSeen() {
        whatsNewTask?.cancel()
        guard appSettings.lastSeenWhatsNewVersion != WhatsNew.version else { return }
        appSettings.lastSeenWhatsNewVersion = WhatsNew.version
        onWhatsNewChange?(false)
    }

    func showWhatsNewAgain() {
        // Asked from the main window, or with the short menu: the note is a page of the window.
        if usesCompactMenu || !isPopoverShown {
            onOpenMainWindow?(.whatsNew)
            return
        }
        page = .whatsNew
    }

    /// People who only dictate via shortcut never open the popover. Show the note once,
    /// after the first dictation has been pasted, unless the next one already started.
    private func scheduleWhatsNewAfterDictation() {
        // With the short menu nothing opens by itself; the menu and the sidebar point to the note
        // (spec OBF-01-RF11).
        guard !usesCompactMenu else { return }
        guard hasUnseenWhatsNew, activeLaunchSource == .hotkeyBackground, whatsNewTask == nil else { return }
        whatsNewTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard let self, !Task.isCancelled else { return }
            self.whatsNewTask = nil
            guard self.hasUnseenWhatsNew, !self.isPopoverShown, !(self.activeWorkflow?.phase.isActive ?? false) else { return }
            NotificationCenter.default.post(name: .showWhatsNew, object: nil)
        }
    }

    // MARK: - Settings Persistence

    private static let settingsURL: URL = {
        try? AppSupportPaths.ensureAppSupportDirectoryExists()
        return AppSupportPaths.settingsURL
    }()

    private func saveSettings() {
        guard !DiktatCleanupService.didRemoveUserData else { return }
        let container = SettingsContainer(
            app: appSettings,
            transcription: transcriptionSettings,
            textImprovement: textImprovementSettings,
            dampfAblassen: dampfAblassenSettings,
            emojiText: emojiTextSettings
        )
        if let data = try? JSONEncoder().encode(container) {
            try? data.write(to: Self.settingsURL)
        }
    }

    private static func loadAppSettings() -> AppSettings {
        loadContainer()?.app ?? AppSettings()
    }

    private static func loadTranscriptionSettings() -> TranscriptionSettings {
        loadContainer()?.transcription ?? TranscriptionSettings()
    }

    private static func loadTextImprovementSettings() -> TextImprovementSettings {
        loadContainer()?.textImprovement ?? TextImprovementSettings()
    }

    private static func loadDampfAblassenSettings() -> DampfAblassenSettings {
        loadContainer()?.dampfAblassen ?? DampfAblassenSettings()
    }

    private static func loadEmojiTextSettings() -> EmojiTextSettings {
        loadContainer()?.emojiText ?? EmojiTextSettings()
    }

    private static func loadContainer() -> SettingsContainer? {
        guard let data = try? Data(contentsOf: settingsURL) else { return nil }
        return try? JSONDecoder().decode(SettingsContainer.self, from: data)
    }

    func refreshAccessibilityPermission() {
        #if DEBUG
        if MacSnapshots.folder != nil { return }
        #endif
        accessibilityPermissionGranted = AccessibilityPermissionService.currentStatus()
        microphoneDenied = MicrophonePermission.isDenied
    }

    func requestAccessibilityPermission() {
        hasRequestedAccessibility = true
        accessibilityPermissionGranted = AccessibilityPermissionService.requestPermissionPrompt()
        AccessibilityPermissionService.openSystemSettings()

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.refreshAccessibilityPermission()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
            self?.refreshAccessibilityPermission()
        }
    }

    /// Clears a stale grant, then asks again so Diktat shows up fresh in System Settings.
    func resetAccessibilityPermission() async -> Bool {
        guard await AccessibilityPermissionService.resetPermission() else { return false }
        requestAccessibilityPermission()
        return true
    }

    /// Up to 1.13 a new Mac started with Whisper Small selected. On Apple Silicon Parakeet
    /// Ultra is the better choice; switch while nothing has been downloaded yet.
    private func preferParakeetIfNothingInstalled() {
        // Once only, so a later deliberate choice of Whisper Small is kept.
        guard !appSettings.hasCheckedParakeetDefault else { return }
        appSettings.hasCheckedParakeetDefault = true
        guard ParakeetTranscriber.isSupported,
              LocalTranscriptionService.installedModels().isEmpty,
              appSettings.selectedLocalTranscriptionModelName == LocalTranscriptionService.recommendedFastModelName else {
            return
        }
        appSettings.selectedLocalTranscriptionModelName = ParakeetTranscriber.modelName
    }

    private func autoSelectFastLocalModelIfNeeded() {
        guard !appSettings.hasAutoSelectedFastLocalModel,
              LocalTranscriptionService.shouldAutoSelectRecommendedFastModel(
                currentModelName: appSettings.selectedLocalTranscriptionModelName
              ) else {
            return
        }

        appSettings.selectedLocalTranscriptionModelName = LocalTranscriptionService.recommendedFastModelName
        appSettings.hasAutoSelectedFastLocalModel = true
    }

    /// Macs with Parakeet v3 from an earlier version get Ultra in the background, on a network
    /// without a data limit; until it is ready, dictation keeps using v3. Tried again at the
    /// next launch if it does not finish.
    private func upgradeParakeetIfNeeded() {
        ParakeetTranscriber.files.removeLegacyIfUpgraded()
        guard ParakeetTranscriber.needsUpgrade else { return }
        Task.detached(priority: .utility) {
            guard await UnmeteredNetwork.isAvailable() else { return }
            try? await ParakeetTranscriber.shared.upgrade()
        }
    }

    private func prewarmLocalTranscriptionIfNeeded() {
        guard LocalTranscriptionService.isModelInstalled(resolvedLocalModelName) else {
            return
        }

        let modelName = resolvedLocalModelName
        Task.detached(priority: .utility) {
            try? await LocalTranscriptionService.shared.prepare(modelName: modelName)
        }
    }

    private func handleWorkflowOutput(_ dictated: String) {
        // The AI modes write on their own; the Swiss spelling applies to them as well.
        var text = SwissSpelling.ifEnabled(dictated)
        // The AI modes shape their own paragraphs; word-for-word dictation gets them here.
        if appSettings.automaticParagraphs, let type = activeWorkflow?.type, type == .tapTalk || type == .localTapTalk {
            text = TranscriptParagraphService.format(text, language: transcriptionSettings.language)
        }
        if let type = activeWorkflow?.type {
            history.add(text, workflow: type)
        }
        if let failure = activeWorkflow?.rewriteFailure {
            // The AI step failed and `text` is what was said. It goes to the clipboard and not
            // unasked into the field: a rant meant for the WTF mode is not what belongs there.
            copyToClipboard(text)
            lastInsertion = nil
            lastInsertionNotice = String(localized: "Der KI-Schritt ist fehlgeschlagen (\(failure)). Dein wortgenauer Text liegt in der Zwischenablage.")
            menuBarStatus = .copied(activeWorkflow?.type)
            if activeLaunchSource == .hotkeyBackground {
                page = .main
            }
            scheduleWorkflowCleanup(for: activeWorkflow, after: 2.8)
            return
        }
        var output = text
        var transcript = activeWorkflow?.transcript
        if appSettings.fitToSurroundingText, let field = activeField {
            output = InsertionFitter.fit(text, before: field.textBefore, after: field.textAfter)
            transcript = transcript.map { InsertionFitter.fit($0, before: field.textBefore, after: field.textAfter) }
        }
        let target = activePasteTarget
        let field = targetField
        let finishing = activeWorkflow
        let type = finishing?.type
        if activeLaunchSource == .hotkeyBackground {
            page = .main
        }
        Task { [weak self] in
            // An AI mode takes a few seconds; meanwhile the user may have clicked into
            // another field. Then the text goes to the clipboard, not into the wrong place.
            if let start = await field?.value, let pid = target?.processIdentifier {
                let bundleID = target?.bundleIdentifier
                let now = await Task.detached(priority: .userInitiated) {
                    FocusedFieldReader.focusSpot(pid: pid, bundleID: bundleID, textFieldOnly: false)
                }.value
                if let now, !now.isSameField(as: start) {
                    guard let self else { return }
                    self.copyToClipboard(output)
                    self.lastInsertion = nil
                    // A dictation started meanwhile keeps its own status and is not reset.
                    if self.activeWorkflow === finishing {
                        self.menuBarStatus = .copied(type)
                        self.scheduleWorkflowCleanup(for: finishing, after: 2.8)
                    }
                    return
                }
            }
            guard let self else { return }
            self.pasteAtCursor(output, target: target)
            if let transcript, let type, transcript != output, target != nil {
                self.lastInsertion = LastInsertion(inserted: output, transcript: transcript, mode: type, target: target, at: Date())
                self.lastInsertionNotice = nil
            } else {
                self.lastInsertion = nil
            }
            self.scheduleWhatsNewAfterDictation()
            self.scheduleWorkflowCleanup(for: finishing, after: 1.05)
        }
    }

    /// "Wortgenau statt KI-Text": replaces the text an AI mode just inserted with what was
    /// said. Selects it in the field through Accessibility and pastes over it; where the app
    /// does not allow that, the word-for-word text goes to the clipboard.
    func insertTranscriptInstead() {
        guard let last = lastInsertion else { return }
        lastInsertion = nil
        guard let pid = last.target?.processIdentifier else {
            copyToClipboard(last.transcript)
            lastInsertionNotice = String(localized: "Ersetzen ging hier nicht. Der wortgenaue Text liegt in der Zwischenablage.")
            return
        }
        Task { [weak self] in
            let selected = await Task.detached(priority: .userInitiated) {
                FocusedFieldReader.selectBeforeCursor(last.inserted, pid: pid)
            }.value
            guard let self else { return }
            if selected {
                self.pasteAtCursor(last.transcript, target: last.target)
                self.lastInsertionNotice = nil
            } else {
                self.copyToClipboard(last.transcript)
                self.lastInsertionNotice = String(localized: "Ersetzen ging in dieser App nicht. Der wortgenaue Text liegt in der Zwischenablage.")
            }
        }
    }

    /// "Wortgenau statt KI-Text" is offered for a few minutes after an AI mode inserted text.
    var offersTranscriptInstead: Bool {
        guard let lastInsertion else { return false }
        return Date().timeIntervalSince(lastInsertion.at) < 10 * 60
    }

    private func configureWorkflowHandlers<T: Workflow>(_ workflow: T) {
        workflow.onOutput = { [weak self, weak workflow] text in
            // A dictation that was replaced or cancelled meanwhile must not be pasted with the
            // state of the one running now.
            guard let self, let workflow, workflow === self.activeWorkflow else { return }
            self.handleWorkflowOutput(text)
        }
        workflow.onPhaseChange = { [weak self, weak workflow] phase in
            guard let self, let workflow else { return }
            self.handleWorkflowPhaseChange(phase, workflow: workflow)
        }
    }

    private func handleWorkflowPhaseChange(_ phase: WorkflowPhase, workflow: any Workflow) {
        // A late phase of a replaced or cancelled workflow belongs to nobody any more: its
        // error must not end the dictation running now, nor unmute its recording.
        guard workflow === activeWorkflow else { return }
        menuBarStatusResetTask?.cancel()
        // Sound comes back as soon as the recording ends, not after the transcription.
        if !workflow.isRecording {
            audioMuter.restoreIfNeeded()
        }

        switch phase {
        case .idle:
            if activeWorkflow == nil {
                menuBarStatus = .idle
            }

        case .running(let message):
            menuBarStatus = workflow.isRecording
                ? .recording(workflow.type)
                : .processing(workflow.type)
            // Shortcut users never see the popover; a long model preparation would look
            // like a hang. Show the hint once.
            if message == LocalTranscriptionService.slowPreparationMessage, !isPopoverShown, !usesCompactMenu {
                NotificationCenter.default.post(name: .showPopover, object: nil)
            }

        case .done:
            menuBarStatus = .success(workflow.type)

        case .error(let message):
            menuBarStatus = .error(workflow.type)
            microphoneDenied = MicrophonePermission.isDenied
            // With the short menu no page shows a failed dictation, however it was started.
            if activeLaunchSource == .hotkeyBackground || usesCompactMenu {
                // A tap on the key without a word leaves no notice; the symbol blinks, as before.
                lastDictationFailure = DictationFailure.staysAsNotice(message) ? message : nil
                activeWorkflow = nil
                activePasteTarget = nil
                page = .main
            }
            scheduleMenuBarStatusReset(after: 1.6)
        }
    }

    /// Resets `workflow` after `delay`, unless another dictation has replaced it by then.
    private func scheduleWorkflowCleanup(for workflow: (any Workflow)?, after delay: TimeInterval) {
        guard let workflow, workflow === activeWorkflow else { return }

        workflowCleanupTask?.cancel()
        let workflowID = ObjectIdentifier(workflow)

        workflowCleanupTask = Task { @MainActor [weak self] in
            // `try?` alone would run the cleanup at once when the task is cancelled.
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self, let activeWorkflow = self.activeWorkflow else { return }
            guard ObjectIdentifier(activeWorkflow) == workflowID else { return }

            activeWorkflow.reset()
            self.activeWorkflow = nil
            self.activePasteTarget = nil
            self.activeLaunchSource = .manual
            // The workflow page has nothing to show without a workflow; an open popover on it
            // would be empty and without a way back.
            if !self.isPopoverShown || self.page == .workflow {
                self.page = .main
            }
            self.menuBarStatus = .idle
        }
    }

    private func scheduleMenuBarStatusReset(after delay: TimeInterval) {
        menuBarStatusResetTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self else { return }
            if self.activeWorkflow == nil || !(self.activeWorkflow?.phase.isActive ?? false) {
                self.menuBarStatus = .idle
            }
        }
    }

    /// Reads the target field in the background while recording starts. Nothing is read
    /// when neither setting needs it.
    private func readActiveField() {
        fieldReadTask?.cancel()
        activeField = nil
        guard appSettings.fitToSurroundingText || appSettings.aiSeesFieldContext,
              let target = activePasteTarget else { return }
        let pid = target.processIdentifier
        let bundleID = target.bundleIdentifier
        fieldReadTask = Task { [weak self] in
            let field = await Task.detached(priority: .userInitiated) {
                FocusedFieldReader.field(pid: pid, bundleID: bundleID)
            }.value
            guard !Task.isCancelled else { return }
            self?.activeField = field
        }
    }

    /// Text around the cursor for the AI modes, when the user allowed it.
    private var fieldContextForAI: @MainActor () -> String? {
        { [weak self] in
            guard let self, self.appSettings.aiSeesFieldContext else { return nil }
            return self.activeField?.aiContext
        }
    }

    private func capturePasteTarget(for source: WorkflowLaunchSource) -> PasteTarget? {
        switch source {
        case .manual:
            return lastPopoverPasteTarget
        case .hotkeyBackground:
            return captureCurrentFrontmostApp()
        }
    }

    private func attemptPasteTrusted(
        text: String,
        target: PasteTarget?,
        attemptsRemaining: Int
    ) {
        let ownPid = NSRunningApplication.current.processIdentifier
        let frontmostPid = NSWorkspace.shared.frontmostApplication?.processIdentifier

        if let target {
            if frontmostPid == target.processIdentifier {
                performPaste(text)
                return
            }

            target.application.activate(options: [])
        } else if frontmostPid != ownPid {
            performPaste(text)
            return
        }

        guard attemptsRemaining > 0 else {
            // Target never came to the front: keep the text available for a manual paste.
            copyToClipboard(text)
            return
        }

        let delay: TimeInterval
        switch attemptsRemaining {
        case 16...:
            delay = 0.015
        case 8...15:
            delay = 0.025
        default:
            delay = 0.04
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            self?.attemptPasteTrusted(
                text: text,
                target: target,
                attemptsRemaining: attemptsRemaining - 1
            )
        }
    }

    private func performPaste(_ text: String) {
        if appSettings.restoreClipboardAfterPaste {
            ClipboardPasteService.shared.paste(text) {
                Self.postPasteShortcut()
            }
        } else {
            copyToClipboard(text)
            Self.postPasteShortcut()
        }
    }

    private static func postPasteShortcut() {
        let source = CGEventSource(stateID: .hidSystemState)
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true)
        keyDown?.flags = .maskCommand
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false)
        keyUp?.flags = .maskCommand
        keyDown?.post(tap: .cghidEventTap)
        keyUp?.post(tap: .cghidEventTap)
    }

    private func captureCurrentFrontmostApp() -> PasteTarget? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }

        let ownPid = NSRunningApplication.current.processIdentifier
        guard app.processIdentifier != ownPid else { return nil }

        return PasteTarget(
            bundleIdentifier: app.bundleIdentifier,
            processIdentifier: app.processIdentifier,
            application: app
        )
    }
}

private struct SettingsContainer: Codable {
    var app: AppSettings?
    var transcription: TranscriptionSettings
    var textImprovement: TextImprovementSettings
    var dampfAblassen: DampfAblassenSettings?
    var emojiText: EmojiTextSettings?
}

// MARK: - Notification for Popover Dismissal

extension Notification.Name {
    static let dismissPopover = Notification.Name("dismissPopover")
    static let chooseAudioFile = Notification.Name("chooseAudioFile")
    static let showWhatsNew = Notification.Name("showWhatsNew")
    static let showPopover = Notification.Name("showPopover")
}

struct LastInsertion {
    let inserted: String
    let transcript: String
    let mode: WorkflowType
    fileprivate let target: PasteTarget?
    let at: Date
}

private struct PasteTarget {
    let bundleIdentifier: String?
    let processIdentifier: pid_t
    let application: NSRunningApplication
}
