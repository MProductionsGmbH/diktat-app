import Foundation

/// What a click on the menu bar symbol shows (spec OBF-01, docs/specs/aufgeraeumte-oberflaeche.md).
enum MenuBarStyle: String, Codable, CaseIterable, Identifiable {
    /// A short menu; everything else is in the main window.
    case compact
    /// The window with model, style, modes and settings, as before OBF-01.
    case expanded

    static let standard: MenuBarStyle = .compact

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .compact: return String(localized: "Kompakt")
        case .expanded: return String(localized: "Erweitert")
        }
    }
}

/// How the dictation shortcut is used, for the menu and the start page.
enum DictationHint {
    /// "halten und sprechen", next to the shortcut shown as a key.
    static func text(holdsShortcut: Bool) -> String {
        holdsShortcut ? String(localized: "halten und sprechen") : String(localized: "dr\u{00FC}cken und sprechen")
    }

    /// "fn halten und sprechen" as one sentence.
    static func sentence(shortcut: String, holdsShortcut: Bool) -> String {
        holdsShortcut
            ? String(localized: "\(shortcut) halten und sprechen")
            : String(localized: "\(shortcut) dr\u{00FC}cken und sprechen")
    }
}

/// A dictation that ended without a text.
enum DictationFailure {
    /// What the modes report when the key was only tapped or nothing was said.
    static var nothingRecorded: String { String(localized: "Keine Aufnahme erkannt.") }

    /// Whether the short menu and the start page keep the message until the next dictation
    /// (spec OBF-01-AK11). A tap without a word is no failure: the symbol blinks and that is all.
    static func staysAsNotice(_ message: String) -> Bool {
        message != nothingRecorded
    }
}

/// The lines of the short menu for a given state, in order. Pure logic, so it is tested without
/// AppKit; `CompactMenuController` turns the entries into an `NSMenu`.
///
/// The state holds no dictated text, only whether there is one: the menu never shows what was
/// said (OBF-01-AK12).
enum CompactMenu {
    /// What needs the user's attention. The status line shows the most important one.
    enum Attention: Equatable {
        case setupNeeded
        case modelMissing
        case microphoneDenied
        case noMicrophone
        case lidClosed
        case microphoneQuiet(percent: Int)
        case pasteNotAllowed
        case dictationFailed
        case meetingRecording
        case meetingProcessing

        var title: String {
            switch self {
            case .setupNeeded: return String(localized: "Einrichtung n\u{00F6}tig")
            case .modelMissing: return String(localized: "Sprachmodell fehlt")
            case .microphoneDenied: return String(localized: "Aufnehmen braucht das Mikrofon")
            case .noMicrophone: return String(localized: "Kein Mikrofon gefunden")
            case .lidClosed: return String(localized: "MacBook ist zugeklappt")
            case .microphoneQuiet(let percent): return String(localized: "Mikrofon sehr leise eingestellt (\(percent) %)")
            case .pasteNotAllowed: return String(localized: "Einf\u{00FC}gen braucht Bedienungshilfen")
            case .dictationFailed: return String(localized: "Diktat fehlgeschlagen")
            case .meetingRecording: return String(localized: "Meeting wird aufgenommen")
            case .meetingProcessing: return String(localized: "Meeting wird ausgewertet")
            }
        }

        /// Lower comes first: what stops dictation, then what spoils it, then what is only good to know.
        fileprivate var rank: Int {
            switch self {
            case .setupNeeded: return 0
            case .modelMissing: return 1
            case .microphoneDenied: return 2
            case .noMicrophone: return 3
            case .lidClosed: return 4
            case .microphoneQuiet: return 5
            case .pasteNotAllowed: return 6
            case .dictationFailed: return 7
            case .meetingRecording: return 8
            case .meetingProcessing: return 9
            }
        }
    }

    enum Action: Equatable {
        case startDictation
        case stopDictation
        case openWindow
        case openMeetings
        case chooseAudioFile
        case copyLastText
        /// The UID of the microphone; empty follows the Mac's default input.
        case selectMicrophone(String)
        case selectCleanup(SpeechCleanupLevel)
        case openSettings
        case checkForUpdates
        case showNews
        case quit
    }

    /// One line of a submenu. Without an action it is shown but cannot be chosen.
    struct Choice: Equatable {
        let title: String
        let isSelected: Bool
        let action: Action?
    }

    enum Entry: Equatable {
        /// A line that only informs.
        case info(String)
        case separator
        case command(title: String, key: String?, action: Action, isEnabled: Bool)
        /// A line with its current value on the right and the choices behind it.
        case submenu(title: String, value: String, choices: [Choice])
    }

    struct State {
        var shortcut = "fn"
        /// The shortcut is held while speaking; false: pressed to start and again to stop.
        var holdsShortcut = true
        var isRecording = false
        /// The recording ended and the text is being written.
        var isProcessing = false
        /// A speech model is there, so "Diktat starten" can work.
        var canDictate = true
        var attention: [Attention] = []
        /// A meeting is being recorded or evaluated.
        var meetingIsRunning = false
        var hasLastText = false
        var microphoneName = ""
        var microphones: [Choice] = []
        var cleanupLevel: SpeechCleanupLevel = .light
        /// Diktat updates itself from within the app (installed in /Applications, feed set).
        var offersUpdateCheck = true
        var canCheckForUpdates = true
        var hasUnreadNews = false
        var version = ""
    }

    static func statusLine(for state: State) -> String {
        if state.isRecording {
            return String(localized: "Aufnahme l\u{00E4}uft")
        }
        if state.isProcessing {
            return String(localized: "Wird transkribiert \u{2026}")
        }
        if let attention = state.attention.min(by: { $0.rank < $1.rank }) {
            return attention.title
        }
        return String(localized: "Bereit. \(DictationHint.sentence(shortcut: state.shortcut, holdsShortcut: state.holdsShortcut))")
    }

    static func entries(for state: State) -> [Entry] {
        var entries: [Entry] = [.info(statusLine(for: state))]
        if state.hasUnreadNews {
            entries.append(.command(title: String(localized: "Neu in Diktat"), key: nil, action: .showNews, isEnabled: true))
        }
        entries.append(.separator)

        if state.isRecording {
            entries.append(.command(title: String(localized: "Aufnahme stoppen"), key: nil, action: .stopDictation, isEnabled: true))
        } else {
            entries.append(.command(
                title: String(localized: "Diktat starten"), key: nil, action: .startDictation,
                isEnabled: state.canDictate && !state.isProcessing
            ))
        }
        entries.append(.command(title: String(localized: "Diktat \u{00F6}ffnen"), key: "o", action: .openWindow, isEnabled: true))
        entries.append(.command(
            title: state.meetingIsRunning ? String(localized: "Meeting \u{00F6}ffnen") : String(localized: "Meeting starten \u{2026}"),
            key: nil, action: .openMeetings, isEnabled: true
        ))
        entries.append(.command(title: String(localized: "Audiodatei umwandeln \u{2026}"), key: nil, action: .chooseAudioFile, isEnabled: true))
        entries.append(.command(title: String(localized: "Letzten Text kopieren"), key: nil, action: .copyLastText, isEnabled: state.hasLastText))
        entries.append(.separator)

        entries.append(.submenu(title: String(localized: "Mikrofon"), value: shortened(state.microphoneName), choices: state.microphones))
        entries.append(.submenu(
            title: String(localized: "Gl\u{00E4}ttung"),
            value: state.cleanupLevel.displayName,
            choices: SpeechCleanupLevel.allCases.map {
                Choice(title: $0.displayName, isSelected: $0 == state.cleanupLevel, action: .selectCleanup($0))
            }
        ))
        entries.append(.separator)

        entries.append(.command(title: String(localized: "Einstellungen \u{2026}"), key: ",", action: .openSettings, isEnabled: true))
        if state.offersUpdateCheck {
            entries.append(.command(
                title: String(localized: "Nach Updates suchen \u{2026}"), key: nil, action: .checkForUpdates,
                isEnabled: state.canCheckForUpdates
            ))
        }
        entries.append(.separator)

        entries.append(.command(title: String(localized: "Diktat beenden"), key: "q", action: .quit, isEnabled: true))
        entries.append(.info(String(localized: "Version \(state.version)")))
        return entries
    }

    /// The microphones to choose from: the Mac's default first, then what is plugged in, and the
    /// chosen one as "Nicht angeschlossen" while it is away (as in the settings).
    static func microphoneChoices(
        preferredUID: String?,
        devices: [(uid: String, name: String)],
        defaultName: String?
    ) -> [Choice] {
        let system = defaultName.map { String(localized: "Systemstandard (\($0))") } ?? String(localized: "Systemstandard")
        var choices = [Choice(title: system, isSelected: preferredUID == nil, action: .selectMicrophone(""))]
        choices += devices.map {
            Choice(title: $0.name, isSelected: $0.uid == preferredUID, action: .selectMicrophone($0.uid))
        }
        if let preferredUID, !devices.contains(where: { $0.uid == preferredUID }) {
            choices.append(Choice(title: String(localized: "Nicht angeschlossen"), isSelected: true, action: nil))
        }
        return choices
    }

    /// A long name must not widen the menu or the header of the start page without end.
    static func shortened(_ name: String, limit: Int = 30) -> String {
        guard name.count > limit else { return name }
        return name.prefix(limit - 1).trimmingCharacters(in: .whitespaces) + "\u{2026}"
    }
}
