import SwiftUI

/// The pages of the main window. With the short menu (spec OBF-01) the window is where everything
/// beyond the menu lives: the start page with the history, the modes, meetings and the settings
/// (the dictionary is one of its tabs).
enum MainWindowPage: String, CaseIterable, Identifiable {
    case start
    case modes
    case meetings
    case audioFile
    case settings
    case whatsNew

    /// The sidebar from the top: what people do.
    static let upper: [MainWindowPage] = [.start, .modes, .meetings, .audioFile]
    /// At the bottom of the sidebar: what they look up now and then.
    static let lower: [MainWindowPage] = [.settings, .whatsNew]

    var id: String { rawValue }

    var title: String {
        switch self {
        case .start: return String(localized: "Start")
        case .modes: return String(localized: "Modi")
        case .meetings: return String(localized: "Meetings")
        case .audioFile: return String(localized: "Audiodatei")
        case .settings: return String(localized: "Einstellungen")
        case .whatsNew: return String(localized: "Neu in Diktat")
        }
    }

    var icon: String {
        switch self {
        case .start: return "house"
        case .modes: return "slider.horizontal.3"
        case .meetings: return "person.2.wave.2"
        case .audioFile: return "waveform"
        case .settings: return "gearshape"
        case .whatsNew: return "gift"
        }
    }
}

struct MainWindowView: View {
    @Bindable var appState: AppState

    static let sidebarWidth: CGFloat = 220

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: Self.sidebarWidth)

            Divider().opacity(0.6)

            VStack(spacing: 0) {
                switch appState.mainWindowPage {
                case .start:
                    MainStartPage(appState: appState)
                case .modes:
                    MainModesPage(appState: appState)
                case .meetings:
                    MainMeetingsPage(appState: appState)
                case .audioFile:
                    MainAudioFilePage(appState: appState)
                case .settings:
                    MainSettingsPage(appState: appState)
                case .whatsNew:
                    MainWhatsNewPage(appState: appState)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DiktatSurface.windowBackground)
        }
        .tint(DiktatTheme.accent)
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            BrandRow()
                .padding(.horizontal, 10)
                .padding(.top, 8)
                .padding(.bottom, 18)

            sidebarItems(MainWindowPage.upper)

            Spacer(minLength: 12)

            sidebarItems(MainWindowPage.lower)
                .padding(.bottom, 12)

            if let provider = appState.providerInUse {
                // The AI modes send the recognized text to a provider: "everything on this Mac"
                // would not be true.
                VStack(alignment: .leading, spacing: 4) {
                    Label("Sprache auf diesem Mac", systemImage: "lock.open.fill")
                        .font(.ui(12, .semibold))
                        .foregroundStyle(DiktatTheme.accent)
                    Text("Die KI-Modi senden den erkannten Text an \(provider). Kein Konto, keine Telemetrie. Audio wird nach dem Diktat gelöscht.")
                        .font(.ui(11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(DiktatTheme.accent.opacity(0.10)))
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Alles auf diesem Mac", systemImage: "lock.fill")
                        .font(.ui(12, .semibold))
                        .foregroundStyle(DiktatTheme.ready)
                    Text("Kein Konto, keine Telemetrie. Audio wird nach dem Diktat gelöscht.")
                        .font(.ui(11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(DiktatTheme.ready.opacity(0.12)))
            }

            Text(MainWindowView.versionText)
                .font(.ui(11))
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 10)
                .padding(.top, 10)
        }
        .padding(12)
        .frame(maxHeight: .infinity)
        .background(DiktatTheme.inset.opacity(0.7))
    }

    private func sidebarItems(_ pages: [MainWindowPage]) -> some View {
        VStack(spacing: 2) {
            ForEach(pages) { page in
                SidebarItem(
                    page: page,
                    isSelected: appState.mainWindowPage == page,
                    badge: page == .meetings && (appState.meeting.isRecording || appState.meeting.isProcessing),
                    warning: page == .meetings && appState.meeting.problem != nil,
                    unread: page == .whatsNew && appState.hasUnseenWhatsNew
                ) {
                    // "Meetings" again while one is open: back to the list.
                    if page == .meetings, appState.mainWindowPage == .meetings {
                        appState.meeting.close()
                    }
                    appState.mainWindowPage = page
                }
            }
        }
    }

    static var versionText: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = (info["CFBundleShortVersionString"] as? String) ?? "?"
        return "v\(version)"
    }
}

private struct SidebarItem: View {
    let page: MainWindowPage
    let isSelected: Bool
    let badge: Bool
    /// The running meeting has a problem: outranks the plain recording dot.
    var warning = false
    /// The release note has not been opened yet.
    var unread = false
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: page.icon)
                    .font(.ui(14, .semibold))
                    .frame(width: 20)
                Text(page.title)
                    .font(.ui(13.5, isSelected ? .semibold : .regular))
                Spacer(minLength: 0)
                if warning {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.ui(12, .bold))
                        .foregroundStyle(Color(nsColor: .systemRed))
                        .accessibilityLabel("Problem mit der Aufnahme")
                } else if badge {
                    Circle().fill(DiktatTheme.danger).frame(width: 8, height: 8)
                } else if unread {
                    Circle().fill(isSelected ? DiktatTheme.onTonal : DiktatTheme.accent).frame(width: 8, height: 8)
                        .accessibilityLabel("ungelesen")
                }
            }
            .foregroundStyle(isSelected ? DiktatTheme.onTonal : Color.primary)
            .padding(.horizontal, 10)
            .frame(height: 38)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? DiktatTheme.tonal : (isHovered ? Color.primary.opacity(0.06) : Color.clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The frame every page shares: a title, optional trailing controls and a scrolling body in a readable width.
struct MainPage<Trailing: View, Content: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.ui(24, .bold))
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 12)
                    trailing
                }
                content
            }
            .frame(maxWidth: 720, alignment: .leading)
            .padding(.horizontal, 32)
            .padding(.vertical, 28)
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Modes

struct MainModesPage: View {
    @Bindable var appState: AppState

    var body: some View {
        MainPage(title: String(localized: "Modi")) {
            EmptyView()
        } content: {
            Text("Jeder Modus hat sein eigenes Kürzel. Du hältst es, sprichst, und Diktat schreibt den Text so, wie der Modus es verlangt. Ein Klick startet einen Modus auch ohne Kürzel.")
                .font(.ui(12.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 0) {
                ForEach(Array(WorkflowType.mainMenuCases.enumerated()), id: \.element) { index, type in
                    if index > 0 {
                        Divider().opacity(0.5).padding(.leading, 62).padding(.trailing, 12)
                    }
                    WorkflowRowView(
                        type: type,
                        enabled: appState.isWorkflowAvailable(type),
                        customName: appState.displayName(for: type),
                        subtitle: appState.workflowSubtitle(for: type),
                        hotkeyLabel: appState.hotkeyLabel(for: type)
                    ) {
                        appState.startWorkflow(type)
                    }
                }
            }
            .padding(.vertical, 4)
            .glassPanel()

            AppModeRulesSection(appState: appState)
        }
    }
}

// MARK: - Meetings

struct MainMeetingsPage: View {
    @Bindable var appState: AppState

    var body: some View {
        MeetingView(appState: appState, embedded: true)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
    }
}

// MARK: - Audio file

/// A voice memo or voice message as text: choose a file or drop one here.
struct MainAudioFilePage: View {
    @Bindable var appState: AppState
    @State private var isDropTarget = false

    private var controller: AudioFileController { appState.audioFile }

    var body: some View {
        MainPage(title: String(localized: "Audiodatei")) {
            Button {
                NotificationCenter.default.post(name: .chooseAudioFile, object: AudioFileRequest.window)
            } label: {
                Label(controller.fileName.isEmpty ? "Datei w\u{00E4}hlen ..." : "Andere Datei ...", systemImage: "folder")
            }
            .buttonStyle(.glassAction)
            .disabled(controller.isWorking)
        } content: {
            if controller.fileName.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "waveform")
                        .font(.ui(28, .semibold))
                        .foregroundStyle(DiktatTheme.accent)
                    Text("Sprachmemo, WhatsApp-Sprachnachricht oder andere Audiodatei")
                        .font(.ui(14, .semibold))
                        .multilineTextAlignment(.center)
                    Text("Zieh eine Datei hierher oder w\u{00E4}hle eine aus. Sie wird auf diesem Mac transkribiert und nicht ver\u{00E4}ndert.")
                        .font(.ui(12.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 44)
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity)
                .glassPanel()
            } else {
                AudioFileView(appState: appState, embedded: true)
            }

            AudioFileHistoryList(appState: appState)
        }
        .onAppear { appState.audioFiles.prune() }
        .overlay {
            if isDropTarget {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(DiktatTheme.accent, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                    .padding(12)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard !controller.isWorking, let url = urls.first else { return false }
            controller.transcribe(url, appState: appState)
            return true
        } isTargeted: { isDropTarget = $0 }
    }
}

// MARK: - Settings

struct MainSettingsPage: View {
    @Bindable var appState: AppState

    var body: some View {
        VStack(spacing: 0) {
            Text("Einstellungen")
                .font(.ui(24, .bold))
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: 720, alignment: .leading)
                .padding(.horizontal, 32)
                .padding(.top, 28)
                .padding(.bottom, 14)
                .frame(maxWidth: .infinity)

            SettingsContentView(appState: appState, inWindow: true)
                .frame(maxWidth: 752)
                .frame(maxWidth: .infinity)
        }
    }
}

/// In "Allgemein" of the window: what belongs to the window itself, and how Diktat treats data.
struct MainWindowSettingsSection: View {
    @Bindable var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsSection(title: String(localized: "Fenster")) {
                Toggle(isOn: $appState.appSettings.showsHistoryStatistics) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Statistik auf der Startseite zeigen")
                            .font(.ui(12.5, .semibold))
                        Text("Wörter und Diktate aus dem Verlauf. Nur auf diesem Mac berechnet.")
                            .font(.ui(11.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(.trailingSwitch)
                Text("Das Dock-Symbol erscheint nur, solange dieses Fenster offen ist. Sonst bleibt Diktat unsichtbar in der Menüleiste.")
                    .font(.ui(12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SettingsSection(title: String(localized: "Datenschutz")) {
                Text("Diktat hat kein Konto und kein Backend. Audio, Text und Verlauf bleiben auf diesem Mac. Das Internet erreichen nur der Download der Sprachmodelle (Hugging Face), der Update-Check (GitHub, abschaltbar) und, wenn du einen eigenen Anbieter einträgst, der erkannte Text.")
                    .font(.ui(12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
