import Foundation

/// What the history page of the main window shows: results grouped by day, narrowed by a search, and the
/// optional counts. Pure logic, so it is tested without the window.
enum HistoryOverview {
    enum Day: Equatable {
        case today
        case yesterday
        case date(Date)
    }

    struct Group<Item> {
        let day: Day
        let items: [Item]
    }

    /// The items, newest first, in groups per calendar day.
    static func groups<Item>(
        _ items: [Item],
        date: (Item) -> Date,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [Group<Item>] {
        var result: [Group<Item>] = []
        var currentStart: Date?
        var current: [Item] = []
        func flush() {
            guard let start = currentStart, !current.isEmpty else { return }
            let kind: Day
            if calendar.isDate(start, inSameDayAs: now) {
                kind = .today
            } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(start, inSameDayAs: yesterday) {
                kind = .yesterday
            } else {
                kind = .date(start)
            }
            result.append(Group(day: kind, items: current))
        }
        for item in items.sorted(by: { date($0) > date($1) }) {
            let start = calendar.startOfDay(for: date(item))
            if start != currentStart {
                flush()
                currentStart = start
                current = []
            }
            current.append(item)
        }
        flush()
        return result
    }

    /// Case and accents do not matter; an empty search matches everything.
    static func matches(_ text: String, query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        return text.range(of: trimmed, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: { $0.isWhitespace }).count
    }

    struct Statistics: Equatable {
        let words: Int
        let dictations: Int

        var wordsPerDictation: Int {
            dictations == 0 ? 0 : Int((Double(words) / Double(dictations)).rounded())
        }
    }

    static func statistics(of texts: [String]) -> Statistics {
        Statistics(words: texts.reduce(0) { $0 + wordCount($1) }, dictations: texts.count)
    }

    // MARK: - Header of the start page (spec OBF-01)

    /// One column of the card above the history.
    enum HeaderColumn: Equatable {
        case shortcut(key: String, hint: String)
        case microphone(String)
        case statistics(Statistics)
    }

    /// Shortcut and microphone always; the counts only with a history to count and while the
    /// user wants them (OBF-01-AK14, AK15, RF06).
    static func headerColumns(
        shortcut: String,
        holdsShortcut: Bool,
        microphone: String,
        showsStatistics: Bool,
        historyIsOn: Bool,
        texts: [String]
    ) -> [HeaderColumn] {
        var columns: [HeaderColumn] = [
            .shortcut(key: shortcut, hint: DictationHint.text(holdsShortcut: holdsShortcut)),
            .microphone(CompactMenu.shortened(microphone)),
        ]
        if showsStatistics, historyIsOn, !texts.isEmpty {
            columns.append(.statistics(statistics(of: texts)))
        }
        return columns
    }

    /// How wide each column of the header card is. `ideal` is what each would like for its content.
    ///
    /// With room for all the columns are equally wide; one that needs more than an equal share
    /// keeps its width and the others share the rest. When the room is short the narrow columns
    /// keep theirs and the widest give way, so a long shortcut or a long microphone name is cut
    /// with "…" instead of squeezing its neighbours (OBF-01-RF09).
    ///
    /// `givesWayFirst` is the column of the microphone: only its name may be cut, so it shrinks
    /// before any other does, down to `atLeast`, which still shows how the name begins.
    static func columnWidths(
        ideal: [Double], available: Double, givesWayFirst: Int? = nil, atLeast: Double = 0
    ) -> [Double] {
        guard !ideal.isEmpty else { return [] }
        var ideal = ideal
        if let first = givesWayFirst, ideal.indices.contains(first) {
            let others = ideal.reduce(0, +) - ideal[first]
            ideal[first] = min(ideal[first], max(available - others, min(atLeast, ideal[first])))
        }
        let fits = ideal.reduce(0, +) <= available
        var widths = Array(repeating: 0.0, count: ideal.count)
        var remaining = max(available, 0)
        // Those that keep their own width first: the widest while all fit, the narrowest otherwise.
        var open = ideal.indices.sorted { fits ? ideal[$0] > ideal[$1] : ideal[$0] < ideal[$1] }
        while let next = open.first {
            let share = remaining / Double(open.count)
            let keepsItsWidth = fits ? ideal[next] > share : ideal[next] < share
            guard keepsItsWidth else {
                for index in open { widths[index] = share }
                break
            }
            widths[next] = ideal[next]
            remaining -= ideal[next]
            open.removeFirst()
        }
        return widths
    }
}
