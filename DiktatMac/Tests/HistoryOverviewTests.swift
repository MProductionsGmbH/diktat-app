import XCTest

final class HistoryOverviewTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour))!
    }

    func testGroupsByDayNewestFirst() {
        let now = date(3, 15)
        let items = [date(1, 9), date(3, 8), date(2, 17), date(3, 14), date(2, 10)]
        let groups = HistoryOverview.groups(items, date: { $0 }, now: now, calendar: calendar)
        XCTAssertEqual(groups.map(\.day), [.today, .yesterday, .date(calendar.startOfDay(for: date(1, 9)))])
        XCTAssertEqual(groups.map(\.items.count), [2, 2, 1])
        XCTAssertEqual(groups[0].items, [date(3, 14), date(3, 8)])
    }

    func testNoItemsNoGroups() {
        XCTAssertTrue(HistoryOverview.groups([Date](), date: { $0 }, calendar: calendar).isEmpty)
    }

    func testSearchIgnoresCaseAndAccents() {
        XCTAssertTrue(HistoryOverview.matches("Das Büro öffnet um acht", query: "buro"))
        XCTAssertTrue(HistoryOverview.matches("Das Büro öffnet um acht", query: " ACHT "))
        XCTAssertFalse(HistoryOverview.matches("Das Büro öffnet um acht", query: "neun"))
        XCTAssertTrue(HistoryOverview.matches("Alles", query: "  "))
    }

    func testStatistics() {
        let stats = HistoryOverview.statistics(of: ["Eins zwei drei", "Vier  fünf\nsechs sieben", ""])
        XCTAssertEqual(stats, HistoryOverview.Statistics(words: 7, dictations: 3))
        XCTAssertEqual(stats.wordsPerDictation, 2)
        XCTAssertEqual(HistoryOverview.statistics(of: []).wordsPerDictation, 0)
    }

    // MARK: - Header of the start page (spec OBF-01)

    private func columns(
        holds: Bool = true, statistics: Bool = true, historyIsOn: Bool = true, texts: [String] = ["eins zwei drei", "vier"]
    ) -> [HistoryOverview.HeaderColumn] {
        HistoryOverview.headerColumns(
            shortcut: "fn", holdsShortcut: holds, microphone: "BRIO 4K Stream Edition",
            showsStatistics: statistics, historyIsOn: historyIsOn, texts: texts
        )
    }

    /// OBF-01-AK14
    func testHeaderShowsShortcutMicrophoneAndCounts() {
        XCTAssertEqual(columns(), [
            .shortcut(key: "fn", hint: "halten und sprechen"),
            .microphone("BRIO 4K Stream Edition"),
            .statistics(HistoryOverview.Statistics(words: 4, dictations: 2)),
        ])
        XCTAssertEqual(columns(holds: false).first, .shortcut(key: "fn", hint: "drücken und sprechen"))
    }

    /// OBF-01-AK15
    func testHeaderHasTwoColumnsWithStatisticsSwitchedOff() {
        XCTAssertEqual(columns(statistics: false).count, 2)
        XCTAssertFalse(columns(statistics: false).contains { if case .statistics = $0 { return true } else { return false } })
    }

    /// OBF-01-RF06
    func testHeaderHasNoCountsWithoutAHistory() {
        XCTAssertEqual(columns(historyIsOn: false).count, 2)
        XCTAssertEqual(columns(texts: []).count, 2)
    }

    /// OBF-01-RF09
    func testHeaderCutsALongMicrophoneName() {
        let long = "Sehr langes Konferenzmikrofon im grossen Sitzungszimmer"
        let header = HistoryOverview.headerColumns(
            shortcut: "fn", holdsShortcut: true, microphone: long, showsStatistics: false, historyIsOn: true, texts: []
        )
        XCTAssertEqual(header.last, .microphone(CompactMenu.shortened(long)))
    }

    // MARK: - Widths of the header columns (OBF-01-RF09, long shortcut or long name in a narrow window)

    /// OBF-01-AK14: with room for all, the columns are equally wide.
    func testColumnsShareTheWidthEquallyWhenAllFit() {
        XCTAssertEqual(HistoryOverview.columnWidths(ideal: [100, 100, 100], available: 600), [200, 200, 200])
        XCTAssertEqual(HistoryOverview.columnWidths(ideal: [180, 120], available: 600), [300, 300])
    }

    /// OBF-01-RF09: a column wider than an equal share keeps its width, the others share the rest.
    func testAWideColumnKeepsItsWidthWhileTheRestFits() {
        XCTAssertEqual(HistoryOverview.columnWidths(ideal: [250, 100, 100], available: 600), [250, 175, 175])
        XCTAssertEqual(HistoryOverview.columnWidths(ideal: [260, 240, 50], available: 600), [260, 240, 100])
    }

    /// OBF-01-RF09: when the room is short the widest columns give way, the narrow ones are never cut.
    func testTheWidestColumnsGiveWayWhenTheRoomIsShort() {
        XCTAssertEqual(HistoryOverview.columnWidths(ideal: [400, 100, 100], available: 450), [250, 100, 100])
        XCTAssertEqual(HistoryOverview.columnWidths(ideal: [300, 250, 100], available: 600), [250, 250, 100])
        XCTAssertEqual(HistoryOverview.columnWidths(ideal: [900, 900, 900], available: 600), [200, 200, 200])
    }

    func testColumnWidthsAlwaysFillTheCardAndNeverGoNegative() {
        for ideal in [[0.0, 0, 0], [5, 500, 50], [1000, 1, 1], [333, 333, 334]] {
            for available in [0.0, 120, 594, 720, 2000] {
                let widths = HistoryOverview.columnWidths(ideal: ideal, available: available)
                XCTAssertEqual(widths.reduce(0, +), available, accuracy: 0.001)
                XCTAssertTrue(widths.allSatisfy { $0 >= 0 })
            }
        }
        XCTAssertEqual(HistoryOverview.columnWidths(ideal: [], available: 600), [])
    }

    /// OBF-01-RF09, AK14: in a narrow window only the name of the microphone is cut, down to a
    /// width that still shows its beginning; shortcut and counts keep theirs.
    func testTheMicrophoneColumnGivesWayFirst() {
        XCTAssertEqual(
            HistoryOverview.columnWidths(ideal: [220, 230, 210], available: 594, givesWayFirst: 1, atLeast: 130),
            [220, 164, 210]
        )
        // Not even its smallest width is enough: then the widest of all give way as well.
        XCTAssertEqual(
            HistoryOverview.columnWidths(ideal: [300, 230, 210], available: 594, givesWayFirst: 1, atLeast: 130),
            [254, 130, 210]
        )
        // With room for all nothing changes, and a narrow column is never widened to the minimum.
        XCTAssertEqual(
            HistoryOverview.columnWidths(ideal: [100, 100, 100], available: 600, givesWayFirst: 1, atLeast: 130),
            [200, 200, 200]
        )
        XCTAssertEqual(
            HistoryOverview.columnWidths(ideal: [300, 60, 300], available: 594, givesWayFirst: 1, atLeast: 130),
            [267, 60, 267]
        )
    }
}
