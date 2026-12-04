import XCTest

/// The short menu of the menu bar, spec OBF-01 (docs/specs/aufgeraeumte-oberflaeche.md).
final class CompactMenuTests: XCTestCase {
    private func state(_ change: (inout CompactMenu.State) -> Void = { _ in }) -> CompactMenu.State {
        var state = CompactMenu.State()
        state.shortcut = "fn"
        state.holdsShortcut = true
        state.hasLastText = true
        state.microphoneName = "BRIO 4K Stream Edition"
        state.microphones = [
            CompactMenu.Choice(title: "Systemstandard (MacBook Pro-Mikrofon)", isSelected: false, action: .selectMicrophone("")),
            CompactMenu.Choice(title: "BRIO 4K Stream Edition", isSelected: true, action: .selectMicrophone("brio")),
        ]
        state.cleanupLevel = .medium
        state.version = "0.1.19"
        change(&state)
        return state
    }

    /// Every line as text, separators as "-", so the order reads like the menu.
    private func lines(_ entries: [CompactMenu.Entry]) -> [String] {
        entries.map { entry in
            switch entry {
            case .info(let text): return text
            case .separator: return "-"
            case .command(let title, _, _, _): return title
            case .submenu(let title, _, _): return title
            }
        }
    }

    private func command(_ title: String, in entries: [CompactMenu.Entry]) -> (key: String?, action: CompactMenu.Action, isEnabled: Bool)? {
        for case .command(title, let key, let action, let isEnabled) in entries {
            return (key, action, isEnabled)
        }
        return nil
    }

    private func submenu(_ title: String, in entries: [CompactMenu.Entry]) -> (value: String, choices: [CompactMenu.Choice])? {
        for case .submenu(title, let value, let choices) in entries {
            return (value, choices)
        }
        return nil
    }

    // MARK: - OBF-01-AK01

    func testCompactIsTheStandardAndBothViewsAreNamed() {
        XCTAssertEqual(MenuBarStyle.standard, .compact)
        XCTAssertEqual(MenuBarStyle.allCases.map(\.displayName), ["Kompakt", "Erweitert"])
    }

    // MARK: - OBF-01-AK02

    func testRestingMenuHasExactlyTheLinesOfTheSpecInOrder() {
        let entries = CompactMenu.entries(for: state())
        XCTAssertEqual(lines(entries), [
            "Bereit. fn halten und sprechen",
            "-",
            "Diktat starten",
            "Diktat öffnen",
            "Meeting starten …",
            "Audiodatei umwandeln …",
            "Letzten Text kopieren",
            "-",
            "Mikrofon",
            "Glättung",
            "-",
            "Einstellungen …",
            "Nach Updates suchen …",
            "-",
            "Diktat beenden",
            "Version 0.1.19",
        ])
        XCTAssertEqual(command("Diktat öffnen", in: entries)?.key, "o")
        XCTAssertEqual(command("Einstellungen …", in: entries)?.key, ",")
        XCTAssertEqual(command("Diktat beenden", in: entries)?.key, "q")
        XCTAssertNil(command("Diktat starten", in: entries)?.key)
    }

    func testStatusLineNamesTheShortcutAndHowItIsUsed() {
        XCTAssertEqual(CompactMenu.statusLine(for: state { $0.holdsShortcut = false }), "Bereit. fn drücken und sprechen")
        XCTAssertEqual(CompactMenu.statusLine(for: state { $0.shortcut = "⌥Space" }), "Bereit. ⌥Space halten und sprechen")
    }

    func testEveryCommandLeadsToItsAction() {
        let entries = CompactMenu.entries(for: state())
        XCTAssertEqual(command("Diktat starten", in: entries)?.action, .startDictation)
        XCTAssertEqual(command("Diktat öffnen", in: entries)?.action, .openWindow)
        XCTAssertEqual(command("Meeting starten …", in: entries)?.action, .openMeetings)
        XCTAssertEqual(command("Audiodatei umwandeln …", in: entries)?.action, .chooseAudioFile)
        XCTAssertEqual(command("Letzten Text kopieren", in: entries)?.action, .copyLastText)
        XCTAssertEqual(command("Einstellungen …", in: entries)?.action, .openSettings)
        XCTAssertEqual(command("Nach Updates suchen …", in: entries)?.action, .checkForUpdates)
        XCTAssertEqual(command("Diktat beenden", in: entries)?.action, .quit)
    }

    // MARK: - OBF-01-AK05, RF05, RF09

    func testMicrophoneLineShowsTheActiveOneAndOffersTheOthers() {
        let microphone = submenu("Mikrofon", in: CompactMenu.entries(for: state()))
        XCTAssertEqual(microphone?.value, "BRIO 4K Stream Edition")
        XCTAssertEqual(microphone?.choices.map(\.title), ["Systemstandard (MacBook Pro-Mikrofon)", "BRIO 4K Stream Edition"])
        XCTAssertEqual(microphone?.choices.map(\.isSelected), [false, true])
        XCTAssertEqual(microphone?.choices.first?.action, .selectMicrophone(""))
    }

    func testAMissingMicrophoneIsShownButCannotBeChosen() {
        let choices = CompactMenu.microphoneChoices(
            preferredUID: "gone",
            devices: [(uid: "brio", name: "BRIO 4K Stream Edition")],
            defaultName: "MacBook Pro-Mikrofon"
        )
        XCTAssertEqual(choices.map(\.title), ["Systemstandard (MacBook Pro-Mikrofon)", "BRIO 4K Stream Edition", "Nicht angeschlossen"])
        XCTAssertEqual(choices.map(\.isSelected), [false, false, true])
        XCTAssertNil(choices.last?.action)
    }

    func testMicrophoneChoicesFollowTheSetting() {
        let system = CompactMenu.microphoneChoices(preferredUID: nil, devices: [(uid: "brio", name: "BRIO")], defaultName: nil)
        XCTAssertEqual(system.map(\.title), ["Systemstandard", "BRIO"])
        XCTAssertEqual(system.map(\.isSelected), [true, false])
        let chosen = CompactMenu.microphoneChoices(preferredUID: "brio", devices: [(uid: "brio", name: "BRIO")], defaultName: nil)
        XCTAssertEqual(chosen.map(\.isSelected), [false, true])
        XCTAssertEqual(chosen.last?.action, .selectMicrophone("brio"))
    }

    func testALongMicrophoneNameIsCutWithAnEllipsis() {
        let long = "Sehr langes Konferenzmikrofon im grossen Sitzungszimmer"
        let value = submenu("Mikrofon", in: CompactMenu.entries(for: state { $0.microphoneName = long }))?.value
        XCTAssertEqual(value, CompactMenu.shortened(long))
        XCTAssertTrue(CompactMenu.shortened(long).hasSuffix("…"))
        XCTAssertLessThanOrEqual(CompactMenu.shortened(long).count, 30)
        XCTAssertEqual(CompactMenu.shortened("BRIO"), "BRIO")
    }

    // MARK: - OBF-01-AK06

    func testCleanupLineShowsTheLevelAndOffersAllFour() {
        let cleanup = submenu("Glättung", in: CompactMenu.entries(for: state()))
        XCTAssertEqual(cleanup?.value, "Mittel")
        XCTAssertEqual(cleanup?.choices.map(\.title), ["Leicht", "Mittel", "Stark", "KI-Schreibstil"])
        XCTAssertEqual(cleanup?.choices.map(\.isSelected), [false, true, false, false])
        XCTAssertEqual(cleanup?.choices.map(\.action), [
            .selectCleanup(.light), .selectCleanup(.medium), .selectCleanup(.strong), .selectCleanup(.style),
        ])
    }

    // MARK: - OBF-01-AK07

    func testWhileRecordingTheMenuOffersToStop() {
        let recording = state { $0.isRecording = true }
        let entries = CompactMenu.entries(for: recording)
        XCTAssertEqual(lines(entries)[0], "Aufnahme läuft")
        XCTAssertEqual(lines(entries)[2], "Aufnahme stoppen")
        XCTAssertEqual(command("Aufnahme stoppen", in: entries)?.action, .stopDictation)
        XCTAssertEqual(command("Aufnahme stoppen", in: entries)?.isEnabled, true)
        XCTAssertNil(command("Diktat starten", in: entries))
    }

    /// Stopping while the text is written would throw the dictation away.
    func testWhileTheTextIsWrittenNothingCanBeStartedOrStopped() {
        let entries = CompactMenu.entries(for: state { $0.isProcessing = true })
        XCTAssertEqual(lines(entries)[0], "Wird transkribiert …")
        XCTAssertEqual(command("Diktat starten", in: entries)?.isEnabled, false)
    }

    func testWithoutAModelDictationCannotBeStartedFromTheMenu() {
        let entries = CompactMenu.entries(for: state { $0.canDictate = false })
        XCTAssertEqual(command("Diktat starten", in: entries)?.isEnabled, false)
    }

    // MARK: - OBF-01-AK08

    func testARunningMeetingIsOpenedNotStarted() {
        let entries = CompactMenu.entries(for: state { $0.meetingIsRunning = true })
        XCTAssertNil(command("Meeting starten …", in: entries))
        XCTAssertEqual(command("Meeting öffnen", in: entries)?.action, .openMeetings)
    }

    // MARK: - OBF-01-AK10

    func testLastTextIsGreyWithoutAnEntry() {
        XCTAssertEqual(command("Letzten Text kopieren", in: CompactMenu.entries(for: state()))?.isEnabled, true)
        let empty = CompactMenu.entries(for: state { $0.hasLastText = false })
        XCTAssertEqual(command("Letzten Text kopieren", in: empty)?.isEnabled, false)
    }

    // MARK: - OBF-01-AK11

    func testWhatNeedsAttentionReplacesReady() {
        let cases: [(CompactMenu.Attention, String)] = [
            (.setupNeeded, "Einrichtung nötig"),
            (.modelMissing, "Sprachmodell fehlt"),
            (.microphoneDenied, "Aufnehmen braucht das Mikrofon"),
            (.noMicrophone, "Kein Mikrofon gefunden"),
            (.lidClosed, "MacBook ist zugeklappt"),
            (.microphoneQuiet(percent: 12), "Mikrofon sehr leise eingestellt (12 %)"),
            (.pasteNotAllowed, "Einfügen braucht Bedienungshilfen"),
            (.dictationFailed, "Diktat fehlgeschlagen"),
            (.meetingRecording, "Meeting wird aufgenommen"),
            (.meetingProcessing, "Meeting wird ausgewertet"),
        ]
        for (attention, text) in cases {
            XCTAssertEqual(CompactMenu.statusLine(for: state { $0.attention = [attention] }), text)
        }
    }

    func testTheMostImportantMessageWins() {
        let all: [CompactMenu.Attention] = [
            .meetingRecording, .dictationFailed, .pasteNotAllowed, .microphoneQuiet(percent: 5), .setupNeeded,
        ]
        XCTAssertEqual(CompactMenu.statusLine(for: state { $0.attention = all }), "Einrichtung nötig")
        XCTAssertEqual(CompactMenu.statusLine(for: state { $0.attention = Array(all.dropLast()) }), "Mikrofon sehr leise eingestellt (5 %)")
        XCTAssertEqual(CompactMenu.statusLine(for: state { $0.attention = [.meetingRecording, .pasteNotAllowed] }), "Einfügen braucht Bedienungshilfen")
    }

    /// What Diktat does right now comes before what is missing.
    func testARunningRecordingComesBeforeAnyMessage() {
        let busy = state {
            $0.isRecording = true
            $0.attention = [.pasteNotAllowed]
        }
        XCTAssertEqual(CompactMenu.statusLine(for: busy), "Aufnahme läuft")
    }

    // MARK: - OBF-01-AK12 (forbidden case)

    /// The menu is built from a state that holds no dictated text at all: only whether there is one.
    func testTheMenuShowsNoDictatedText() {
        let entries = CompactMenu.entries(for: state { $0.hasLastText = true })
        var shown: [String] = lines(entries)
        for case .submenu(_, let value, let choices) in entries {
            shown.append(value)
            shown += choices.map(\.title)
        }
        let allowed: Set<String> = [
            "Bereit. fn halten und sprechen", "-", "Diktat starten", "Diktat öffnen", "Meeting starten …",
            "Audiodatei umwandeln …", "Letzten Text kopieren", "Mikrofon", "Glättung", "Einstellungen …",
            "Nach Updates suchen …", "Diktat beenden", "Version 0.1.19",
            "BRIO 4K Stream Edition", "Systemstandard (MacBook Pro-Mikrofon)",
            "Leicht", "Mittel", "Stark", "KI-Schreibstil",
        ]
        XCTAssertEqual(Set(shown).subtracting(allowed), [])
    }

    // MARK: - OBF-01-AK17

    func testUnreadNewsGetALineBelowTheStatus() {
        let entries = CompactMenu.entries(for: state { $0.hasUnreadNews = true })
        XCTAssertEqual(Array(lines(entries).prefix(3)), ["Bereit. fn halten und sprechen", "Neu in Diktat", "-"])
        XCTAssertEqual(command("Neu in Diktat", in: entries)?.action, .showNews)
        XCTAssertNil(command("Neu in Diktat", in: CompactMenu.entries(for: state())))
    }

    // MARK: - OBF-01-RF04

    func testWithoutInAppUpdatesTheLineIsMissing() {
        let entries = CompactMenu.entries(for: state { $0.offersUpdateCheck = false })
        XCTAssertFalse(lines(entries).contains("Nach Updates suchen …"))
        XCTAssertEqual(Array(lines(entries).suffix(5)), ["-", "Einstellungen …", "-", "Diktat beenden", "Version 0.1.19"])
    }

    func testWhileACheckRunsTheLineIsGrey() {
        let entries = CompactMenu.entries(for: state { $0.canCheckForUpdates = false })
        XCTAssertEqual(command("Nach Updates suchen …", in: entries)?.isEnabled, false)
    }

    // MARK: - What counts as a failed dictation (OBF-01-AK11)

    /// A tap on the key without a word is no failure worth a notice: the status line stays "Bereit".
    func testATapWithoutAWordLeavesNoNotice() {
        XCTAssertEqual(DictationFailure.nothingRecorded, "Keine Aufnahme erkannt.")
        XCTAssertFalse(DictationFailure.staysAsNotice(DictationFailure.nothingRecorded))
    }

    func testARealFailureStaysAsNotice() {
        XCTAssertTrue(DictationFailure.staysAsNotice("Das Mikrofon liefert nur Stille."))
        XCTAssertTrue(DictationFailure.staysAsNotice("Keine Aufnahme vorhanden."))
        XCTAssertTrue(DictationFailure.staysAsNotice("Die Transkription ist fehlgeschlagen."))
    }
}
