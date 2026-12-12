//
//  SelectBoxDateValueTests.swift
//  SwiftJsonUITests
//
//  The value a date SelectBox reports and how it reads its dates (ticket
//  2026-12-13-sjui-selectbox-time-value-is-display-text): the mode's fixed
//  shape, apart from dateStringFormat, which shapes the label only. The rows
//  are jsonui-cli's shared/core/select_box_date_value_vectors.json, copied
//  byte for byte into Fixtures/, so iOS, Android and Web report the same
//  strings.
//

import XCTest
@testable import SwiftJsonUI

final class SelectBoxDateValueTests: XCTestCase {

    private struct Vectors: Decodable {
        let patterns: [String: String]
        let compare: [String: [String]]
        let format: [FormatRow]
        let parse: [ParseRow]
    }

    private struct FormatRow: Decodable {
        let mode: String
        let parts: [Int]
        let dateStringFormat: String?
        let value: String
    }

    private struct ParseRow: Decodable {
        let mode: String
        let text: String
        let dateStringFormat: String?
        let parts: [Int?]?
    }

    private func vectors() throws -> Vectors {
        try JSONDecoder().decode(Vectors.self, from: TestFixtures.loadJSON(named: "select_box_date_value_vectors"))
    }

    private func mode(_ name: String) -> SelectBoxView.DatePickerMode {
        switch name {
        case "date": return .date
        case "time": return .time
        case "dateAndTime": return .dateTime
        default:
            XCTFail("a mode the vectors name and the test does not know: \(name)")
            return .date
        }
    }

    /// The device's calendar fields, as the vectors' parts are (local wall clock).
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone.current
        return c
    }

    private func date(_ parts: [Int]) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: parts[3], minute: parts[4])))
    }

    func testThePatternsAreTheVectorsPatterns() throws {
        let v = try vectors()
        XCTAssertEqual(v.patterns.count, 3)
        for (name, pattern) in v.patterns {
            XCTAssertEqual(SelectBoxDateValue.pattern(for: mode(name)), pattern, name)
        }
    }

    func testEveryFormatRow() throws {
        let v = try vectors()
        XCTAssertFalse(v.format.isEmpty)
        for row in v.format {
            let at = try date(row.parts)
            XCTAssertEqual(SelectBoxDateValue.string(from: at, mode: mode(row.mode)), row.value, "\(row)")
            // what the box reports on a pick, whatever its dateStringFormat (SelectBoxView's default when none)
            let picked = SelectBoxView.labelAndValue(at, mode: mode(row.mode), dateStringFormat: row.dateStringFormat ?? "yyyy/MM/dd")
            XCTAssertEqual(picked.value, row.value, "\(row)")
        }
    }

    func testEveryParseRow() throws {
        let v = try vectors()
        XCTAssertFalse(v.parse.isEmpty)
        let fields: [String: Calendar.Component] = ["year": .year, "month": .month, "day": .day, "hour": .hour, "minute": .minute]
        let index = ["year": 0, "month": 1, "day": 2, "hour": 3, "minute": 4]
        for row in v.parse {
            let got = SelectBoxDateValue.date(from: row.text, mode: mode(row.mode), displayFormat: row.dateStringFormat)
            guard let parts = row.parts else {
                XCTAssertNil(got, "\(row)")
                continue
            }
            let at = try XCTUnwrap(got, "\(row)")
            let names = try XCTUnwrap(v.compare[row.mode], row.mode)
            for name in names {
                let component = try XCTUnwrap(fields[name], name)
                XCTAssertEqual(calendar.component(component, from: at), parts[index[name]!], "\(name) of \(row)")
            }
        }
    }

    func testNilAndEmptyReadAsNoDate() {
        XCTAssertNil(SelectBoxDateValue.date(from: nil, mode: .date))
        XCTAssertNil(SelectBoxDateValue.date(from: "", mode: .time, displayFormat: "H:mm"))
    }

    func testATimeUnderTheDefaultFormatKeepsItsTime() throws {
        // dateStringFormat not given: SelectBoxView's default "yyyy/MM/dd" shapes the label, the value is HH:mm
        let at = try date([2026, 12, 13, 14, 5])
        let picked = SelectBoxView.labelAndValue(at, mode: .time, dateStringFormat: "yyyy/MM/dd")
        XCTAssertEqual(picked.value, "14:05")
        XCTAssertEqual(picked.label, AppLanguageDateFormat.formatter("yyyy/MM/dd").string(from: at))
        XCTAssertFalse(picked.label.contains("14"))
    }

    func testTheValueIsTheSameInEveryLanguageAndClock() throws {
        let at = try date([2026, 12, 13, 14, 5])
        let locales = ["ja_JP", "en_US", "en_GB", "ar_SA", "ja_JP@calendar=japanese"].map(Locale.init(identifier:))
        for m in [SelectBoxView.DatePickerMode.date, .time, .dateTime] {
            let values = Set(locales.map { SelectBoxView.labelAndValue(at, mode: m, dateStringFormat: "h:mm a", locale: $0).value })
            XCTAssertEqual(values.count, 1, "\(m): \(values)")
        }
        // the label follows the language (a 12-hour "h:mm a" in English); the value stays 24-hour
        let en = SelectBoxView.labelAndValue(at, mode: .time, dateStringFormat: "h:mm a", locale: Locale(identifier: "en_US"))
        XCTAssertEqual(en.value, "14:05")
        XCTAssertTrue(en.label.hasPrefix("2:05"), en.label)
    }

    func testTheValuesFormatterIsPOSIXGregorianInTheDevicesZone() {
        for m in [SelectBoxView.DatePickerMode.date, .time, .dateTime] {
            let f = SelectBoxDateValue.valueFormatter(m)
            XCTAssertEqual(f.locale.identifier, "en_US_POSIX")
            XCTAssertEqual(f.calendar.identifier, .gregorian)
            XCTAssertEqual(f.timeZone, TimeZone.current)
        }
    }
}
