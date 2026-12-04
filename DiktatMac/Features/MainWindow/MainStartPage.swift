import SwiftUI

// MARK: - Start (spec OBF-01)

/// The first page of the main window: what needs attention, one card with shortcut, microphone and
/// counts, and the history right below.
struct MainStartPage: View {
    #if DEBUG
    /// Design check without a pointer: the images of the start page show the actions of every row.
    static var debugShowsRowActions = false
    #endif

    @Bindable var appState: AppState
    @State private var query = ""
    @State private var confirmClear = false
    @State private var inputs = AudioInputDeviceList()

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = AppLocale.current
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter
    }()

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = AppLocale.current
        formatter.dateStyle = .full
        formatter.timeStyle = .none
        return formatter
    }()

    private var historyIsOn: Bool {
        appState.appSettings.historyRetention != .off
    }

    var body: some View {
        let entries = appState.history.entries
        let shown = entries.filter { HistoryOverview.matches($0.text, query: query) }

        MainPage(title: String(localized: "Start")) {
            EmptyView()
        } content: {
            AttentionNotices(appState: appState, place: .window)

            StartHeaderCard(
                columns: HistoryOverview.headerColumns(
                    shortcut: appState.hotkeyLabel(for: .tapTalk),
                    holdsShortcut: appState.holdsDictationShortcut,
                    microphone: microphoneName,
                    showsStatistics: appState.appSettings.showsHistoryStatistics,
                    historyIsOn: historyIsOn,
                    texts: entries.map(\.text)
                ),
                microphones: CompactMenu.microphoneChoices(
                    preferredUID: appState.appSettings.microphoneUID,
                    devices: inputs.devices.map { (uid: $0.uid, name: $0.name) },
                    defaultName: inputs.defaultName
                ),
                onSelectMicrophone: { appState.selectMicrophone(uid: $0) }
            )

            historyHeader(hasEntries: historyIsOn && !entries.isEmpty)

            if !historyIsOn {
                emptyState(
                    icon: "clock.badge.xmark",
                    title: String(localized: "Verlauf ist aus"),
                    detail: String(localized: "In den Einstellungen unter „Aufnahme & Einfügen“ einschalten.")
                )
            } else if entries.isEmpty {
                emptyState(
                    icon: "clock",
                    title: String(localized: "Noch nichts im Verlauf"),
                    detail: String(localized: "Ergebnisse bleiben \(retentionHint) nur auf diesem Mac, verschlüsselt.")
                )
            } else {
                if shown.isEmpty {
                    emptyState(
                        icon: "magnifyingglass",
                        title: String(localized: "Nichts gefunden"),
                        detail: String(localized: "Kein Eintrag enthält diesen Suchbegriff.")
                    )
                } else {
                    ForEach(Array(HistoryOverview.groups(shown, date: \.createdAt).enumerated()), id: \.offset) { _, group in
                        VStack(alignment: .leading, spacing: 8) {
                            SectionHeader(title: dayTitle(group.day))
                            ForEach(group.items) { entry in
                                StartHistoryRow(
                                    entry: entry,
                                    workflowName: appState.displayName(for: entry.workflow),
                                    timestamp: Self.timeFormatter.string(from: entry.createdAt),
                                    onPaste: { appState.pasteFromHistory(entry) },
                                    onCopy: { appState.copyToClipboard(entry.text) },
                                    onDelete: {
                                        withAnimation(.easeOut(duration: 0.15)) { appState.history.remove(entry) }
                                    }
                                )
                            }
                        }
                    }
                }

                Text(String(localized: "Nur auf diesem Mac, \(retentionHint)."))
                    .font(.ui(11.5))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    /// The microphone a dictation uses now: the chosen one while it is plugged in, else the Mac's.
    private var microphoneName: String {
        if case .device(let device) = MicrophoneSelection.resolve(
            preferredUID: appState.appSettings.microphoneUID, available: inputs.devices
        ) {
            return device.name
        }
        return inputs.defaultName ?? String(localized: "Systemstandard")
    }

    private func historyHeader(hasEntries: Bool) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Text("Verlauf")
                .font(.ui(17, .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 12)
            if hasEntries {
                searchField
                Button("Alles löschen") {
                    confirmClear = true
                }
                .buttonStyle(.subtle)
                .font(.ui(12))
                .foregroundStyle(.secondary)
                .confirmationDialog("Den ganzen Verlauf l\u{00F6}schen?", isPresented: $confirmClear, titleVisibility: .visible) {
                    Button("Alles l\u{00F6}schen", role: .destructive) {
                        withAnimation(.easeOut(duration: 0.15)) { appState.history.clear() }
                    }
                    Button("Abbrechen", role: .cancel) {}
                }
            }
        }
        .padding(.top, 6)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.ui(13))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("Verlauf durchsuchen", text: $query)
                .textFieldStyle(.plain)
                .font(.ui(13))
        }
        .padding(.horizontal, 12)
        .frame(width: 240, height: 34)
        .glassPanel(cornerRadius: 10)
    }

    private func dayTitle(_ day: HistoryOverview.Day) -> String {
        switch day {
        case .today: return String(localized: "Heute")
        case .yesterday: return String(localized: "Gestern")
        case .date(let date): return Self.dayFormatter.string(from: date)
        }
    }

    private var retentionHint: String {
        switch appState.appSettings.historyRetention {
        case .off: return ""
        case .day: return String(localized: "24 Stunden")
        case .week: return String(localized: "7 Tage")
        }
    }

    private func emptyState(icon: String, title: String, detail: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.ui(26, .light))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            Text(title)
                .font(.ui(13.5, .semibold))
            Text(detail)
                .font(.ui(12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

// MARK: - Header card

/// Shortcut, microphone and counts in one card instead of three large ones.
private struct StartHeaderCard: View {
    let columns: [HistoryOverview.HeaderColumn]
    let microphones: [CompactMenu.Choice]
    let onSelectMicrophone: (String) -> Void

    var body: some View {
        HeaderColumnsLayout {
            ForEach(Array(columns.enumerated()), id: \.offset) { index, column in
                content(of: column)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .overlay(alignment: .leading) {
                        if index > 0 {
                            Rectangle()
                                .fill(DiktatTheme.cardEdge)
                                .frame(width: 1)
                        }
                    }
                    .layoutValue(key: HeaderColumnsLayout.GivesWayFirst.self, value: isMicrophone(column))
            }
        }
        .glassPanel(cornerRadius: 16)
    }

    private func isMicrophone(_ column: HistoryOverview.HeaderColumn) -> Bool {
        if case .microphone = column { return true }
        return false
    }

    @ViewBuilder
    private func content(of column: HistoryOverview.HeaderColumn) -> some View {
        switch column {
        case .shortcut(let key, let hint):
            labelled(String(localized: "K\u{00FC}rzel")) {
                // The whole hint, a shortened one, or the key alone: never a single cut letter.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        keyCap(key)
                        Text(hint)
                            .font(.ui(14, .semibold))
                            .lineLimit(1)
                            .fixedSize()
                    }
                    HStack(spacing: 8) {
                        // The key keeps its width; only the words after it are cut.
                        keyCap(key)
                            .layoutPriority(1)
                        Text(hint)
                            .font(.ui(14, .semibold))
                            .lineLimit(1)
                            .frame(minWidth: 70, idealWidth: 70, maxWidth: .infinity, alignment: .leading)
                    }
                    keyCap(key)
                }
                // VoiceOver reads the whole hint, whatever fits on screen.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(key) \(hint)"))
            }

        case .microphone(let name):
            labelled(String(localized: "Mikrofon")) {
                Menu {
                    ForEach(Array(microphones.enumerated()), id: \.offset) { _, choice in
                        Button {
                            if case .selectMicrophone(let uid) = choice.action { onSelectMicrophone(uid) }
                        } label: {
                            if choice.isSelected {
                                Label(choice.title, systemImage: "checkmark")
                            } else {
                                Text(choice.title)
                            }
                        }
                        .disabled(choice.action == nil)
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "mic")
                            .font(.ui(13, .semibold))
                        Text(name)
                            .font(.ui(14, .semibold))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .foregroundStyle(.primary)
                    .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize(horizontal: false, vertical: true)
                .help("Mikrofon w\u{00E4}hlen")
                .accessibilityLabel(String(localized: "Mikrofon w\u{00E4}hlen, aktuell \(name)"))
            }

        case .statistics(let statistics):
            labelled(String(localized: "Statistik")) {
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    count(statistics.words, String(localized: "W\u{00F6}rter"))
                    count(statistics.dictations, String(localized: "Diktate"))
                }
            }
            .help("Nur auf diesem Mac aus dem Verlauf berechnet. Abschaltbar unter Einstellungen.")
        }
    }

    private func keyCap(_ key: String) -> some View {
        Text(key)
            .font(.ui(12.5, .semibold))
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(DiktatTheme.inset))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(DiktatTheme.cardEdge, lineWidth: 1))
    }

    private func labelled<Value: View>(_ label: String, @ViewBuilder value: () -> Value) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.ui(12, .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            value()
        }
    }

    private func count(_ value: Int, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value.formatted(.number.locale(AppLocale.current)))
                .font(.ui(14, .bold))
                .lineLimit(1)
                .layoutPriority(1)
            Text(label)
                .font(.ui(12.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Places the columns of the header card side by side, each as wide as
/// `HistoryOverview.columnWidths` says, all as high as the highest.
private struct HeaderColumnsLayout: Layout {
    /// Marks the column that is cut before the others: the one of the microphone.
    struct GivesWayFirst: LayoutValueKey {
        static let defaultValue = false
    }

    /// Room for the padding, the symbol and the beginning of a name.
    private static let smallestWidthOfTheFirstToGiveWay: Double = 130

    private func widths(for subviews: Subviews, in available: CGFloat) -> [CGFloat] {
        let ideal = subviews.map { Double($0.sizeThatFits(.unspecified).width) }
        return HistoryOverview.columnWidths(
            ideal: ideal, available: Double(available),
            givesWayFirst: subviews.firstIndex { $0[GivesWayFirst.self] },
            atLeast: Self.smallestWidthOfTheFirstToGiveWay
        ).map { CGFloat($0) }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let wanted = subviews.reduce(0) { $0 + $1.sizeThatFits(.unspecified).width }
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? wanted
        let heights = zip(subviews, widths(for: subviews, in: width)).map { subview, width in
            subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }
        return CGSize(width: width, height: heights.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths(for: subviews, in: bounds.width)) {
            subview.place(
                at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                proposal: ProposedViewSize(width: width, height: bounds.height)
            )
            x += width
        }
    }
}

// MARK: - History row

/// One result. "Einfügen", "Kopieren" and the delete button show while the pointer is on the row
/// or the keyboard focus is on one of them; they are always there for the keyboard and VoiceOver
/// (spec OBF-01-AK16). They lie over the end of the text, so the text keeps the whole width and
/// does not jump when they appear.
private struct StartHistoryRow: View {
    let entry: TranscriptHistoryEntry
    let workflowName: String
    let timestamp: String
    let onPaste: () -> Void
    let onCopy: () -> Void
    let onDelete: () -> Void

    private enum Action: Hashable {
        case paste, copy, delete
    }

    @State private var isHovered = false
    @State private var didCopy = false
    @FocusState private var focused: Action?

    private var showsActions: Bool {
        #if DEBUG
        if MainStartPage.debugShowsRowActions { return true }
        #endif
        return isHovered || focused != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(entry.text)
                .font(.ui(13.5))
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            HStack(spacing: 6) {
                Image(systemName: entry.workflow.icon)
                    .font(.ui(10, .semibold))
                    .accessibilityHidden(true)
                Text(workflowName)
                Text(verbatim: "\u{00B7}")
                    .accessibilityHidden(true)
                Text(timestamp)
            }
            .font(.ui(11.5))
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .overlay(alignment: .trailing) { actions }
        .glassPanel(cornerRadius: 12)
        .onHover { isHovered = $0 }
        // VoiceOver reaches the actions from the row as well, whatever is visible.
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Einf\u{00FC}gen"), onPaste)
        .accessibilityAction(named: Text("Kopieren"), copy)
        .accessibilityAction(named: Text("Eintrag l\u{00F6}schen"), onDelete)
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button("Einf\u{00FC}gen", action: onPaste)
                .buttonStyle(.glassAction)
                .focused($focused, equals: .paste)
            Button(didCopy ? String(localized: "Kopiert") : String(localized: "Kopieren"), action: copy)
                .buttonStyle(.glassAction)
                .focused($focused, equals: .copy)
            Button(action: onDelete) {
                Image(systemName: "xmark")
                    .font(.ui(9, .bold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.subtle)
            .focused($focused, equals: .delete)
            .help("Eintrag l\u{00F6}schen")
            .accessibilityLabel("Eintrag l\u{00F6}schen")
        }
        .padding(.leading, 40)
        .padding(.trailing, 12)
        .frame(maxHeight: .infinity)
        .background {
            // The colour of the card, so the text under the buttons is covered, with a soft edge.
            HStack(spacing: 0) {
                LinearGradient(
                    colors: [DiktatTheme.card.opacity(0), DiktatTheme.card],
                    startPoint: .leading, endPoint: .trailing
                )
                .frame(width: 32)
                DiktatTheme.card
            }
        }
        .opacity(showsActions ? 1 : 0)
        .animation(.easeOut(duration: 0.12), value: showsActions)
    }

    private func copy() {
        onCopy()
        didCopy = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { didCopy = false }
    }
}

// MARK: - Neu in Diktat (spec OBF-01-AK17)

/// The release note in the main window. Opening it counts as read.
struct MainWhatsNewPage: View {
    @Bindable var appState: AppState

    var body: some View {
        MainPage(title: String(localized: "Neu in Diktat \(WhatsNew.appVersion)")) {
            EmptyView()
        } content: {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(WhatsNew.items) { item in
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: item.icon)
                            .font(.ui(16, .semibold))
                            .foregroundStyle(DiktatTheme.accent)
                            .frame(width: 26)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title)
                                .font(.ui(14, .semibold))
                            Text(item.detail)
                                .font(.ui(12.5))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassPanel(cornerRadius: 16)
        }
        .onAppear {
            // Design runs render this page without changing any setting.
            if !AppState.isToolRun { appState.markWhatsNewSeen() }
        }
    }
}
