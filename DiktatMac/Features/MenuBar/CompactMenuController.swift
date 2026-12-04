import AppKit

/// Turns the entries of `CompactMenu` into the menu behind the menu bar symbol (spec OBF-01).
/// What the lines are and when they are grey is decided there; this file only draws and reports clicks.
@MainActor
final class CompactMenuController: NSObject {
    private let appState: AppState
    private let perform: (CompactMenu.Action) -> Void

    init(appState: AppState, perform: @escaping (CompactMenu.Action) -> Void) {
        self.appState = appState
        self.perform = perform
    }

    /// A new menu for the state of this moment; it is built on every click.
    func makeMenu() -> NSMenu {
        let state = appState.compactMenuState
        let menu = NSMenu()
        menu.autoenablesItems = false
        for (index, entry) in CompactMenu.entries(for: state).enumerated() {
            menu.addItem(item(for: entry, statusDot: index == 0 ? Self.statusColor(for: state) : nil))
        }
        return menu
    }

    private func item(for entry: CompactMenu.Entry, statusDot: NSColor?) -> NSMenuItem {
        switch entry {
        case .separator:
            return .separator()

        case .info(let text):
            let item = NSMenuItem(title: text, action: nil, keyEquivalent: "")
            item.isEnabled = false
            if let statusDot {
                item.image = Self.dot(statusDot)
            }
            return item

        case .command(let title, let key, let action, let isEnabled):
            let item = NSMenuItem(title: title, action: #selector(run(_:)), keyEquivalent: key ?? "")
            item.target = self
            item.representedObject = ActionBox(action)
            item.isEnabled = isEnabled
            return item

        case .submenu(let title, let value, let choices):
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.badge = NSMenuItemBadge(string: value)
            item.setAccessibilityValue(value)
            let submenu = NSMenu(title: title)
            submenu.autoenablesItems = false
            for choice in choices {
                let line = NSMenuItem(title: choice.title, action: #selector(run(_:)), keyEquivalent: "")
                line.state = choice.isSelected ? .on : .off
                if let action = choice.action {
                    line.target = self
                    line.representedObject = ActionBox(action)
                } else {
                    line.action = nil
                    line.isEnabled = false
                }
                submenu.addItem(line)
            }
            item.submenu = submenu
            return item
        }
    }

    @objc private func run(_ sender: NSMenuItem) {
        guard let box = sender.representedObject as? ActionBox else { return }
        perform(box.action)
    }

    /// `representedObject` wants an object; the action is an enum.
    private final class ActionBox: NSObject {
        let action: CompactMenu.Action
        init(_ action: CompactMenu.Action) { self.action = action }
    }

    // MARK: - Status dot

    /// Green while ready, red while recording, orange when something needs attention. The text of
    /// the line says the same, so the colour is never the only sign.
    private static func statusColor(for state: CompactMenu.State) -> NSColor {
        if state.isRecording { return .systemRed }
        if state.isProcessing { return .systemBlue }
        return state.attention.isEmpty ? .systemGreen : .systemOrange
    }

    private static func dot(_ color: NSColor) -> NSImage {
        let size = NSSize(width: 8, height: 8)
        let image = NSImage(size: size, flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
        image.isTemplate = false
        return image
    }

    #if DEBUG
    /// Design check without a screen: the menu as text, one line per item, as it would be shown.
    func debugDescription() -> String {
        func describe(_ menu: NSMenu, indent: String) -> [String] {
            menu.items.flatMap { item -> [String] in
                if item.isSeparatorItem { return [indent + "----"] }
                var line = indent
                line += item.state == .on ? "✓ " : ""
                line += item.title
                if let badge = item.badge?.stringValue { line += "  [\(badge)]" }
                if !item.keyEquivalent.isEmpty { line += "  ⌘\(item.keyEquivalent.uppercased())" }
                if !item.isEnabled { line += "  (grau)" }
                return [line] + (item.submenu.map { describe($0, indent: indent + "    ") } ?? [])
            }
        }
        return describe(makeMenu(), indent: "").joined(separator: "\n") + "\n"
    }
    #endif
}

// MARK: - State of the app as the menu needs it

extension AppState {
    /// What needs the user's attention right now, in no particular order; the menu shows the most
    /// important one, the start page all of them (spec OBF-01-AK11).
    var attention: [CompactMenu.Attention] {
        var list: [CompactMenu.Attention] = []
        if !isConfigured {
            list.append(.setupNeeded)
        } else if !selectedLocalModelIsInstalled {
            list.append(.modelMissing)
        }
        if microphoneDenied { list.append(.microphoneDenied) }
        switch microphoneIssue {
        case .noInput: list.append(.noMicrophone)
        case .lidClosed: list.append(.lidClosed)
        case .quiet(let percent): list.append(.microphoneQuiet(percent: percent))
        case nil: break
        }
        if !accessibilityPermissionGranted { list.append(.pasteNotAllowed) }
        if lastDictationFailure != nil { list.append(.dictationFailed) }
        if meeting.isRecording {
            list.append(.meetingRecording)
        } else if meeting.isProcessing {
            list.append(.meetingProcessing)
        }
        return list
    }

    /// The name of the microphone a dictation would use now.
    var activeMicrophoneName: String {
        AudioInputDevices.activeDevice()?.name ?? AudioInputDevices.defaultDeviceName() ?? String(localized: "Systemstandard")
    }

    var holdsDictationShortcut: Bool {
        appSettings.hotkeyMode == .hold
    }

    var compactMenuState: CompactMenu.State {
        var state = CompactMenu.State()
        state.shortcut = hotkeyLabel(for: .tapTalk)
        state.holdsShortcut = holdsDictationShortcut
        state.isRecording = activeWorkflow?.isRecording == true
        if let activeWorkflow, case .running = activeWorkflow.phase, !activeWorkflow.isRecording {
            state.isProcessing = true
        }
        state.canDictate = isWorkflowAvailable(.tapTalk)
        state.attention = attention
        state.meetingIsRunning = meeting.isRecording || meeting.isProcessing
        state.hasLastText = appSettings.historyRetention != .off && !history.entries.isEmpty
        state.microphoneName = activeMicrophoneName
        state.microphones = CompactMenu.microphoneChoices(
            preferredUID: appSettings.microphoneUID,
            devices: AudioInputDevices.all().map { (uid: $0.uid, name: $0.name) },
            defaultName: AudioInputDevices.defaultDeviceName()
        )
        state.cleanupLevel = appSettings.speechCleanupLevel
        state.offersUpdateCheck = DiktatInstallLocationService.currentInstallLocation.isCanonicalInstall && appUpdateService.updatesInApp
        state.canCheckForUpdates = appUpdateService.canCheckForUpdates
        state.hasUnreadNews = hasUnseenWhatsNew
        state.version = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "?"
        return state
    }

    /// What a line of the menu does to the settings. Everything that opens a window is the app
    /// delegate's part.
    func selectMicrophone(uid: String) {
        appSettings.microphoneUID = uid.isEmpty ? nil : uid
    }
}
