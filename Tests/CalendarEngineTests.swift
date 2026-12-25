import XCTest
#if canImport(GlassPrintCore)
import GlassPrintCore
#else
@testable import GlassPrint
#endif
import Foundation

final class CalendarEngineTests: XCTestCase {

    private let fixedDate = Date(timeIntervalSince1970: 1_760_000_000)

    private func makeSettings(
        paperWidth: PaperWidth = .mm80,
        autoCut: Bool = true,
        cutMode: CutMode = .partial,
        extraFeedLinesBeforeCut: UInt8 = 3
    ) -> PrinterSettings {
        var settings = PrinterSettings.default
        settings.paperWidth = paperWidth
        settings.autoCut = autoCut
        settings.cutMode = cutMode
        settings.extraFeedLinesBeforeCut = extraFeedLinesBeforeCut
        return settings
    }

    private func containsWholeDay(_ lines: [String], day: Int) -> Bool {
        let pattern = "(?<!\\d)\(day)(?!\\d)"
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return false
        }
        return lines.contains { line in
            let range = NSRange(line.startIndex..<line.endIndex, in: line)
            return regex.firstMatch(in: line, range: range) != nil
        }
    }

    private func containsSequence(_ haystack: [UInt8], _ needle: [UInt8]) -> Bool {
        guard !needle.isEmpty, haystack.count >= needle.count else {
            return false
        }
        for i in 0...(haystack.count - needle.count) {
            if Array(haystack[i..<(i + needle.count)]) == needle {
                return true
            }
        }
        return false
    }

    private func containsCaseInsensitiveText(_ bytes: [UInt8], _ text: String) -> Bool {
        let decoded = String(decoding: bytes, as: UTF8.self)
        return decoded.range(of: text, options: .caseInsensitive) != nil
    }

    private func assertESCPOSHeaderAndCutBehavior(
        jobName: String,
        build: (PrinterSettings) -> Data,
        expectedText: String? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for width in PaperWidth.allCases {
            let partialCut = Array(build(makeSettings(paperWidth: width, autoCut: true, cutMode: .partial)))
            XCTAssertEqual(
                Array(partialCut.prefix(2)),
                [0x1B, 0x40],
                "\(jobName) (\(width)) missing ESC @ header",
                file: file,
                line: line
            )
            XCTAssertEqual(
                Array(partialCut.suffix(4)),
                [0x1D, 0x56, 0x42, 0x00],
                "\(jobName) (\(width)) missing partial cut GS V 66 0",
                file: file,
                line: line
            )
            if let expectedText {
                XCTAssertTrue(
                    containsCaseInsensitiveText(partialCut, expectedText),
                    "\(jobName) (\(width)) missing expected text \"\(expectedText)\"",
                    file: file,
                    line: line
                )
            }

            let fullCut = Array(build(makeSettings(paperWidth: width, autoCut: true, cutMode: .full)))
            XCTAssertEqual(
                Array(fullCut.prefix(2)),
                [0x1B, 0x40],
                "\(jobName) (\(width)) full-cut missing ESC @ header",
                file: file,
                line: line
            )
            XCTAssertEqual(
                Array(fullCut.suffix(4)),
                [0x1D, 0x56, 0x41, 0x00],
                "\(jobName) (\(width)) missing full cut GS V 65 0",
                file: file,
                line: line
            )

            let noCut = Array(build(makeSettings(paperWidth: width, autoCut: false)))
            XCTAssertEqual(
                Array(noCut.prefix(2)),
                [0x1B, 0x40],
                "\(jobName) (\(width)) no-cut missing ESC @ header",
                file: file,
                line: line
            )
            XCTAssertFalse(
                containsSequence(noCut, [0x1D, 0x56, 0x42]),
                "\(jobName) (\(width)) emitted partial cut when autoCut is false",
                file: file,
                line: line
            )
            XCTAssertFalse(
                containsSequence(noCut, [0x1D, 0x56, 0x41]),
                "\(jobName) (\(width)) emitted full cut when autoCut is false",
                file: file,
                line: line
            )
        }
    }

    // MARK: - Metadata

    func testCalendarFunKindMetadata() {
        let allCases = CalendarFunKind.allCases
        XCTAssertEqual(allCases, [.monthCalendar, .weeklyPlanner, .billSplitter, .fortuneSlip, .triviaCard, .wouldYouRather])
        XCTAssertEqual(Set(allCases.map(\.id)).count, 6)

        for kind in allCases {
            XCTAssertFalse(kind.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(kind.systemImage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    // MARK: - Month Calendar

    func testCalendarLinesFeb2024LeapYearContainsDay29() {
        for width in PaperWidth.allCases {
            let lines = ThermalCalendarEngine.calendarLines(
                year: 2024,
                month: 2,
                highlightDay: nil,
                paperWidth: width
            )
            XCTAssertFalse(lines.isEmpty)
            for day in 1...29 {
                XCTAssertTrue(
                    containsWholeDay(lines, day: day),
                    "Feb 2024 (\(width)) missing day \(day)"
                )
            }
            for renderedLine in lines {
                XCTAssertLessThanOrEqual(
                    renderedLine.count,
                    width.charactersPerLineFontA,
                    "Feb 2024 (\(width)) exceeded Font A width: \"\(renderedLine)\""
                )
            }
        }
    }

    func testCalendarLinesFeb2026NonLeapYearExcludesDay29() {
        for width in PaperWidth.allCases {
            let lines = ThermalCalendarEngine.calendarLines(
                year: 2026,
                month: 2,
                highlightDay: nil,
                paperWidth: width
            )
            XCTAssertFalse(lines.isEmpty)
            XCTAssertTrue(containsWholeDay(lines, day: 28), "Feb 2026 (\(width)) missing day 28")
            XCTAssertFalse(containsWholeDay(lines, day: 29), "Feb 2026 (\(width)) should not contain day 29")
            for renderedLine in lines {
                XCTAssertLessThanOrEqual(
                    renderedLine.count,
                    width.charactersPerLineFontA,
                    "Feb 2026 (\(width)) exceeded Font A width: \"\(renderedLine)\""
                )
            }
        }
    }

    func testCalendarLinesHighlightDayMarksChosenDay() {
        let cases: [(year: Int, month: Int, day: Int)] = [
            (2024, 2, 29),
            (2026, 2, 14)
        ]

        for entry in cases {
            for width in PaperWidth.allCases {
                let plain = ThermalCalendarEngine.calendarLines(
                    year: entry.year,
                    month: entry.month,
                    highlightDay: nil,
                    paperWidth: width
                )
                let highlighted = ThermalCalendarEngine.calendarLines(
                    year: entry.year,
                    month: entry.month,
                    highlightDay: entry.day,
                    paperWidth: width
                )

                XCTAssertNotEqual(
                    highlighted,
                    plain,
                    "Highlighting \(entry.year)-\(entry.month)-\(entry.day) (\(width)) should alter calendar output"
                )
                XCTAssertEqual(highlighted.count, plain.count + 1)
                XCTAssertEqual(highlighted.last, "[\(entry.day)] = Marked Day")

                let differingLines = zip(plain, highlighted.dropLast())
                    .filter { $0.0 != $0.1 }
                    .map(\.1)
                XCTAssertFalse(differingLines.isEmpty)
                XCTAssertTrue(
                    differingLines.contains { $0.contains("[\(entry.day)]") },
                    "Highlighted line for \(entry.year)-\(entry.month)-\(entry.day) (\(width)) should mark [\(entry.day)]"
                )

                for renderedLine in highlighted {
                    XCTAssertLessThanOrEqual(
                        renderedLine.count,
                        width.charactersPerLineFontA,
                        "Highlighted \(entry.year)-\(entry.month) (\(width)) exceeded Font A width: \"\(renderedLine)\""
                    )
                }
            }
        }
    }

    func testCalendarLinesVariousMonthsFitPaperWidth() {
        let samples: [(year: Int, month: Int, days: Int)] = [
            (2025, 1, 31),
            (2026, 4, 30),
            (2026, 12, 31)
        ]

        for sample in samples {
            for width in PaperWidth.allCases {
                let lines = ThermalCalendarEngine.calendarLines(
                    year: sample.year,
                    month: sample.month,
                    highlightDay: sample.days,
                    paperWidth: width
                )
                XCTAssertTrue(containsWholeDay(lines, day: 1))
                XCTAssertTrue(containsWholeDay(lines, day: sample.days))
                XCTAssertFalse(containsWholeDay(lines, day: sample.days + 1))

                for renderedLine in lines {
                    XCTAssertLessThanOrEqual(
                        renderedLine.count,
                        width.charactersPerLineFontA,
                        "\(sample.year)-\(sample.month) (\(width)) exceeded Font A width: \"\(renderedLine)\""
                    )
                }
            }
        }
    }

    // MARK: - Weekly Planner

    func testWeeklyPlannerLinesContainMonThroughSunAndFitPaperWidth() {
        let expectedMarkers = ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"]
        let weekTitle = "Week of Dec 21"

        for width in PaperWidth.allCases {
            let lines = ThermalCalendarEngine.weeklyPlannerLines(
                weekTitle: weekTitle,
                paperWidth: width
            )
            XCTAssertFalse(lines.isEmpty)

            let joinedUpper = lines.joined(separator: "\n").uppercased()
            XCTAssertTrue(
                joinedUpper.contains(weekTitle.uppercased()),
                "Weekly planner (\(width)) missing weekTitle"
            )
            for marker in expectedMarkers {
                XCTAssertTrue(
                    joinedUpper.contains(marker),
                    "Weekly planner (\(width)) missing day marker \(marker)"
                )
            }
            XCTAssertTrue(
                joinedUpper.contains("[ ]"),
                "Weekly planner (\(width)) should include checklist boxes"
            )

            for renderedLine in lines {
                XCTAssertLessThanOrEqual(
                    renderedLine.count,
                    width.charactersPerLineFontA,
                    "Weekly planner (\(width)) exceeded Font A width: \"\(renderedLine)\""
                )
            }
        }
    }

    // MARK: - Bill Split

    func testComputeBillSplitExactMath() {
        let clean = ThermalCalendarEngine.computeBillSplit(
            BillSplitInput(title: "Team Lunch", subtotal: 100.0, tipPercent: 20.0, peopleCount: 4)
        )
        XCTAssertEqual(clean.subtotal, 100.0, accuracy: 1e-9)
        XCTAssertEqual(clean.tipAmount, 20.0, accuracy: 1e-9)
        XCTAssertEqual(clean.total, 120.0, accuracy: 1e-9)
        XCTAssertEqual(clean.perPerson, 30.0, accuracy: 1e-9)

        let fractional = ThermalCalendarEngine.computeBillSplit(
            BillSplitInput(title: "Dinner Split", subtotal: 84.50, tipPercent: 18.0, peopleCount: 4)
        )
        XCTAssertEqual(fractional.subtotal, 84.50, accuracy: 1e-9)
        XCTAssertEqual(fractional.tipAmount, 15.21, accuracy: 1e-9)
        XCTAssertEqual(fractional.total, 99.71, accuracy: 1e-9)
        XCTAssertEqual(fractional.perPerson, 24.9275, accuracy: 1e-9)

        let zeroTip = ThermalCalendarEngine.computeBillSplit(
            BillSplitInput(title: "Coffee", subtotal: 15.0, tipPercent: 0.0, peopleCount: 2)
        )
        XCTAssertEqual(zeroTip.subtotal, 15.0, accuracy: 1e-9)
        XCTAssertEqual(zeroTip.tipAmount, 0.0, accuracy: 1e-9)
        XCTAssertEqual(zeroTip.total, 15.0, accuracy: 1e-9)
        XCTAssertEqual(zeroTip.perPerson, 7.5, accuracy: 1e-9)
    }

    func testComputeBillSplitClampsPeopleCountAndNegativeInputs() {
        let zeroPeople = ThermalCalendarEngine.computeBillSplit(
            BillSplitInput(title: "Solo", subtotal: 40.0, tipPercent: 15.0, peopleCount: 0)
        )
        XCTAssertEqual(zeroPeople.subtotal, 40.0, accuracy: 1e-9)
        XCTAssertEqual(zeroPeople.tipAmount, 6.0, accuracy: 1e-9)
        XCTAssertEqual(zeroPeople.total, 46.0, accuracy: 1e-9)
        XCTAssertEqual(zeroPeople.perPerson, 46.0, accuracy: 1e-9)

        let negativePeople = ThermalCalendarEngine.computeBillSplit(
            BillSplitInput(title: "Negative People", subtotal: 25.0, tipPercent: 10.0, peopleCount: -3)
        )
        XCTAssertEqual(negativePeople.total, 27.5, accuracy: 1e-9)
        XCTAssertEqual(negativePeople.perPerson, 27.5, accuracy: 1e-9)

        let negativeSubtotal = ThermalCalendarEngine.computeBillSplit(
            BillSplitInput(title: "Negative Subtotal", subtotal: -25.0, tipPercent: 20.0, peopleCount: 2)
        )
        XCTAssertEqual(negativeSubtotal.subtotal, 0.0, accuracy: 1e-9)
        XCTAssertEqual(negativeSubtotal.tipAmount, 0.0, accuracy: 1e-9)
        XCTAssertEqual(negativeSubtotal.total, 0.0, accuracy: 1e-9)
        XCTAssertEqual(negativeSubtotal.perPerson, 0.0, accuracy: 1e-9)

        let negativeTip = ThermalCalendarEngine.computeBillSplit(
            BillSplitInput(title: "Negative Tip", subtotal: 50.0, tipPercent: -12.0, peopleCount: 2)
        )
        XCTAssertEqual(negativeTip.subtotal, 50.0, accuracy: 1e-9)
        XCTAssertEqual(negativeTip.tipAmount, 0.0, accuracy: 1e-9)
        XCTAssertEqual(negativeTip.total, 50.0, accuracy: 1e-9)
        XCTAssertEqual(negativeTip.perPerson, 25.0, accuracy: 1e-9)

        let combinedInvalid = ThermalCalendarEngine.computeBillSplit(
            BillSplitInput(title: "Invalid", subtotal: -10.0, tipPercent: -5.0, peopleCount: 0)
        )
        XCTAssertEqual(combinedInvalid.subtotal, 0.0, accuracy: 1e-9)
        XCTAssertEqual(combinedInvalid.tipAmount, 0.0, accuracy: 1e-9)
        XCTAssertEqual(combinedInvalid.total, 0.0, accuracy: 1e-9)
        XCTAssertEqual(combinedInvalid.perPerson, 0.0, accuracy: 1e-9)
    }

    // MARK: - Random Fortune

    func testRandomFortuneDeterministicAndLuckyNumbersValid() {
        let first = ThermalCalendarEngine.randomFortune(seed: 123_456_789)
        let second = ThermalCalendarEngine.randomFortune(seed: 123_456_789)
        XCTAssertEqual(first, second)
        XCTAssertEqual(first.quote, second.quote)
        XCTAssertEqual(first.luckyNumbers, second.luckyNumbers)

        var seenQuotes = Set<String>()
        var seenNumberSets = Set<[Int]>()

        for seed in UInt64(1)...UInt64(30) {
            let fortune = ThermalCalendarEngine.randomFortune(seed: seed)
            XCTAssertFalse(fortune.quote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(fortune.author.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(fortune.mood.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            XCTAssertEqual(fortune.luckyNumbers.count, 6, "Seed \(seed) should yield 6 lucky numbers")
            XCTAssertEqual(Set(fortune.luckyNumbers).count, 6, "Seed \(seed) lucky numbers must be unique")
            XCTAssertEqual(
                fortune.luckyNumbers,
                fortune.luckyNumbers.sorted(),
                "Seed \(seed) lucky numbers must be sorted ascending"
            )
            XCTAssertTrue(
                fortune.luckyNumbers.allSatisfy { (1...59).contains($0) },
                "Seed \(seed) lucky numbers must be in 1...59: \(fortune.luckyNumbers)"
            )

            seenQuotes.insert(fortune.quote)
            seenNumberSets.insert(fortune.luckyNumbers)
        }

        XCTAssertGreaterThan(seenQuotes.count, 1, "Expected different seeds to sample multiple quotes")
        XCTAssertGreaterThan(seenNumberSets.count, 1, "Expected different seeds to generate distinct lucky number sets")
    }

    // MARK: - ESC/POS Builders

    func testBuildMonthCalendarESCPOSHeaderAndAutoCut() {
        assertESCPOSHeaderAndCutBehavior(
            jobName: "buildMonthCalendarESCPOS",
            build: { settings in
                ThermalCalendarEngine.buildMonthCalendarESCPOS(
                    year: 2024,
                    month: 2,
                    highlightDay: 29,
                    title: "Leap Month",
                    notesPrompt: true,
                    settings: settings
                )
            },
            expectedText: "Leap Month"
        )

        let withNotes = ThermalCalendarEngine.buildMonthCalendarESCPOS(
            year: 2024,
            month: 2,
            highlightDay: 29,
            title: "Leap Month",
            notesPrompt: true,
            settings: makeSettings(paperWidth: .mm80, autoCut: true)
        )
        let withoutNotes = ThermalCalendarEngine.buildMonthCalendarESCPOS(
            year: 2024,
            month: 2,
            highlightDay: 29,
            title: "Leap Month",
            notesPrompt: false,
            settings: makeSettings(paperWidth: .mm80, autoCut: true)
        )
        XCTAssertGreaterThan(withNotes.count, withoutNotes.count)
    }

    func testBuildWeeklyPlannerESCPOSHeaderAndAutoCut() {
        assertESCPOSHeaderAndCutBehavior(
            jobName: "buildWeeklyPlannerESCPOS",
            build: { settings in
                ThermalCalendarEngine.buildWeeklyPlannerESCPOS(
                    weekTitle: "Sprint Week 52",
                    settings: settings
                )
            },
            expectedText: "Sprint Week 52"
        )
    }

    func testBuildBillSplitESCPOSHeaderAndAutoCut() {
        let input = BillSplitInput(
            title: "Bistro Split",
            subtotal: 120.0,
            tipPercent: 18.0,
            peopleCount: 4,
            pickedPayerName: "Jordan",
            participantNames: ["Alex", "Sam", "Jordan", "Taylor"]
        )

        assertESCPOSHeaderAndCutBehavior(
            jobName: "buildBillSplitESCPOS",
            build: { settings in
                ThermalCalendarEngine.buildBillSplitESCPOS(
                    input: input,
                    settings: settings,
                    now: fixedDate
                )
            },
            expectedText: "Bistro Split"
        )

        let payload = Array(ThermalCalendarEngine.buildBillSplitESCPOS(
            input: input,
            settings: makeSettings(paperWidth: .mm80, autoCut: true),
            now: fixedDate
        ))
        XCTAssertTrue(containsCaseInsensitiveText(payload, "Jordan"))
    }

    func testBuildFortuneESCPOSHeaderAndAutoCut() {
        let fortune = ThermalCalendarEngine.randomFortune(seed: 42)

        assertESCPOSHeaderAndCutBehavior(
            jobName: "buildFortuneESCPOS",
            build: { settings in
                ThermalCalendarEngine.buildFortuneESCPOS(
                    fortune: fortune,
                    settings: settings,
                    now: fixedDate
                )
            },
            expectedText: fortune.author
        )
    }
}
