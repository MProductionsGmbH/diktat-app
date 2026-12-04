import SwiftUI

/// What is missing or wrong right now, each with its way out. The same notices stand in the
/// window of the menu bar ("Erweitert") and on the start page of the main window, where the short
/// menu sends people for the whole text (spec OBF-01-AK11).
struct AttentionNotices: View {
    enum Place {
        /// The window of the menu bar. It has its own card for a Mac that is not set up and a
        /// page for a running dictation, so the notices for those stay out.
        case menuBar
        /// The start page of the main window.
        case window
    }

    @Bindable var appState: AppState
    let place: Place

    var body: some View {
        if place == .window {
            windowOnlyNotices
        }

        if DiktatInstallLocationService.shouldOfferMoveToApplications {
            NoticeRow(
                icon: "externaldrive.badge.plus",
                title: String(localized: "Nach /Applications verschieben"),
                detail: String(localized: "So startet Diktat zuverl\u{00E4}ssig mit dem Mac und bekommt Updates."),
                actionTitle: String(localized: "Pr\u{00FC}fen"),
                action: openSettings
            )
        }

        if !appState.accessibilityPermissionGranted {
            NoticeRow(
                icon: "hand.raised.fill",
                title: String(localized: "Einf\u{00FC}gen braucht Bedienungshilfen"),
                detail: String(localized: "Nach Updates kann macOS die Freigabe neu verlangen."),
                actionTitle: String(localized: "\u{00D6}ffnen"),
                action: { appState.requestAccessibilityPermission() }
            )
        }

        if appState.microphoneDenied {
            NoticeRow(
                icon: "mic.slash.fill",
                title: String(localized: "Aufnehmen braucht das Mikrofon"),
                detail: String(localized: "Diktat ist in den Systemeinstellungen f\u{00FC}r das Mikrofon nicht erlaubt."),
                tint: DiktatTheme.danger,
                actionTitle: String(localized: "\u{00D6}ffnen"),
                action: {
                    MicrophonePermission.openSystemSettings()
                    // Back from System Settings, the notice follows the new state.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { appState.refreshAccessibilityPermission() }
                }
            )
        }

        if appState.offersTranscriptInstead, let last = appState.lastInsertion {
            NoticeRow(
                icon: "arrow.uturn.backward",
                title: String(localized: "Wortgenau statt \(last.mode.displayName)"),
                detail: String(localized: "Ersetzt den eben eingef\u{00FC}gten Text durch dein w\u{00F6}rtliches Diktat."),
                actionTitle: String(localized: "Ersetzen"),
                action: { appState.insertTranscriptInstead() }
            )
        }

        if let notice = appState.lastInsertionNotice {
            NoticeRow(
                icon: "doc.on.clipboard",
                title: notice,
                actionTitle: "OK",
                action: { appState.lastInsertionNotice = nil }
            )
        }

        switch appState.microphoneIssue {
        case .noInput:
            NoticeRow(
                icon: "mic.slash",
                title: String(localized: "Kein Mikrofon gefunden"),
                detail: String(localized: "Bei zugeklapptem MacBook ein Headset oder externes Mikrofon anschlie\u{00DF}en."),
                tint: DiktatTheme.danger,
                actionTitle: String(localized: "Ton"),
                action: { MicrophoneCheck.openSoundSettings() }
            )
        case .quiet(let percent):
            NoticeRow(
                icon: "speaker.wave.1",
                title: String(localized: "Mikrofon sehr leise eingestellt (\(percent) %)"),
                detail: String(localized: "Dann gehen W\u{00F6}rter verloren. In den Systemeinstellungen unter Ton, Eingang lauter stellen."),
                actionTitle: String(localized: "Ton"),
                action: { MicrophoneCheck.openSoundSettings() }
            )
        case .lidClosed:
            NoticeRow(
                icon: "laptopcomputer",
                title: String(localized: "MacBook ist zugeklappt"),
                detail: String(localized: "Dann nimmt das eingebaute Mikrofon nichts auf. W\u{00E4}hle unter Mikrofon ein anderes, zum Beispiel das der Webcam, oder klappe den Deckel auf."),
                tint: DiktatTheme.danger
            )
        case nil:
            EmptyView()
        }

        if appState.meeting.isRecording || appState.meeting.isProcessing {
            NoticeRow(
                icon: "person.2.wave.2.fill",
                title: appState.meeting.isRecording ? String(localized: "Meeting wird aufgenommen") : String(localized: "Meeting wird ausgewertet"),
                actionTitle: String(localized: "\u{00D6}ffnen"),
                action: openMeeting
            )
        }
    }

    /// What the window of the menu bar shows in places of its own.
    @ViewBuilder
    private var windowOnlyNotices: some View {
        if !appState.isConfigured {
            NoticeRow(
                icon: "checklist",
                title: String(localized: "Einrichtung n\u{00F6}tig"),
                detail: String(localized: "Der Assistent f\u{00FC}hrt durch Mikrofon, Einf\u{00FC}gen und Sprachmodell. Diktat transkribiert direkt auf diesem Mac."),
                actionTitle: String(localized: "Einrichtung starten"),
                action: {
                    // The assistant lives in the window of the menu bar, in both views.
                    appState.openSetupAssistant()
                    NotificationCenter.default.post(name: .showPopover, object: nil)
                }
            )
        } else if !appState.selectedLocalModelIsInstalled {
            NoticeRow(
                icon: "arrow.down.circle",
                title: String(localized: "Sprachmodell fehlt"),
                detail: String(localized: "\(appState.selectedLocalModelDisplayName) ist noch nicht installiert."),
                tint: DiktatTheme.danger,
                actionTitle: String(localized: "Einstellungen"),
                action: openSettings
            )
        }

        if let mode = appState.unavailableMode, appState.isConfigured, !appState.isWorkflowAvailable(mode) {
            NoticeRow(
                icon: "key",
                title: String(localized: "\(appState.displayName(for: mode)) kann noch nicht starten"),
                detail: appState.workflowSubtitle(for: mode),
                actionTitle: String(localized: "Einstellungen"),
                action: openSettings
            )
        }

        if let failure = appState.lastDictationFailure {
            NoticeRow(
                icon: "exclamationmark.triangle.fill",
                title: String(localized: "Diktat fehlgeschlagen"),
                detail: failure,
                tint: DiktatTheme.danger,
                actionTitle: "OK",
                action: { appState.lastDictationFailure = nil }
            )
        }
    }

    private func openSettings() {
        switch place {
        case .menuBar: appState.page = .settings
        case .window: appState.mainWindowPage = .settings
        }
    }

    private func openMeeting() {
        switch place {
        case .menuBar: appState.page = .meeting
        case .window: appState.mainWindowPage = .meetings
        }
    }
}
