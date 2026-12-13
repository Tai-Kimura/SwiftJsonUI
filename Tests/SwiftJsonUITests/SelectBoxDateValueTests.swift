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
        let bounds: [ParseRow]
        let timeBounds: [TimeBoundsRow]
    }

    private struct TimeBoundsRow: Decodable {
        let minimumDate: String?
        let maximumDate: String?
        let pick: String
        let value: String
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

    /// A row's reading: nil when its parts are null, else the compared fields equal.
    private func check(_ got: Date?, _ row: ParseRow, _ v: Vectors, _ path: String) throws {
        let fields: [String: Calendar.Component] = ["year": .year, "month": .month, "day": .day, "hour": .hour, "minute": .minute]
        let index = ["year": 0, "month": 1, "day": 2, "hour": 3, "minute": 4]
        guard let parts = row.parts else {
            XCTAssertNil(got, "\(path): \(row)")
            return
        }
        let at = try XCTUnwrap(got, "\(path): \(row)")
        let names = try XCTUnwrap(v.compare[row.mode], row.mode)
        for name in names {
            let component = try XCTUnwrap(fields[name], name)
            XCTAssertEqual(calendar.component(component, from: at), parts[index[name]!], "\(path): \(name) of \(row)")
        }
    }

    func testEveryParseRow() throws {
        let v = try vectors()
        XCTAssertFalse(v.parse.isEmpty)
        for row in v.parse {
            try check(SelectBoxDateValue.date(from: row.text, mode: mode(row.mode), displayFormat: row.dateStringFormat), row, v, "date(from:)")
        }
    }

    // MARK: - bounds (minimumDate / maximumDate), on each path

    func testEveryBoundsRow() throws {
        let v = try vectors()
        XCTAssertFalse(v.bounds.isEmpty)
        for row in v.bounds {
            try check(SelectBoxDateValue.date(from: row.text, mode: mode(row.mode), displayFormat: row.dateStringFormat), row, v, "date(from:)")
        }
    }

    /// The Dynamic path: SelectBoxConverter.dates(of:data:), the reading convert itself uses for its
    /// minimumDate / maximumDate, from a declared component (the mode spelled as the layout spells it).
    func testTheDynamicConvertersBoundsReadEveryBoundsRow() throws {
        let v = try vectors()
        for row in v.bounds {
            var json: [String: Any] = ["type": "SelectBox", "id": "box", "selectItemType": "Date", "datePickerMode": row.mode,
                                       "minimumDate": row.text, "maximumDate": row.text]
            if let format = row.dateStringFormat { json["dateStringFormat"] = format }
            let component = try JSONDecoder().decode(DynamicComponent.self, from: JSONSerialization.data(withJSONObject: json))
            XCTAssertEqual(SelectBoxConverter.datePickerMode(of: component), mode(row.mode), "\(row)")
            let dates = SelectBoxConverter.dates(of: component, data: [:])
            try check(dates.minimum, row, v, "Dynamic minimumDate")
            try check(dates.maximum, row, v, "Dynamic maximumDate")
        }
    }

    /// The UIKit path: SJUISelectBox made from its attributes, its minimumDate / maximumDate.
    func testUIKitsSelectBoxReadsEveryBoundsRow() throws {
        let v = try vectors()
        let spelled = ["date": "date", "time": "time", "dateAndTime": "datetime"]   // UIKit's own spelling of the modes
        for row in v.bounds {
            var attr: [String: Any] = ["type": "SelectBox", "id": "box", "selectItemType": "Date",
                                       "datePickerMode": try XCTUnwrap(spelled[row.mode]), "minimumDate": row.text, "maximumDate": row.text]
            if let format = row.dateStringFormat { attr["dateStringFormat"] = format }
            let box = SJUISelectBox(attr: JSON(attr))
            try check(box.minimumDate, row, v, "UIKit minimumDate")
            try check(box.maximumDate, row, v, "UIKit maximumDate")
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

    // MARK: - timeBounds (a time field's minimumDate / maximumDate in effect)

    /// The days a time is picked on: the bounds hold on whichever day it is.
    private func days() throws -> [Date] {
        [try date([2026, 12, 13, 0, 0]), try date([2027, 3, 1, 0, 0])]
    }

    /// `time` ("HH:mm") on `day`, as the wheel hands a pick back (the day kept, its hour and minute).
    private func at(_ time: String, on day: Date) throws -> Date {
        let t = try XCTUnwrap(SelectBoxDateValue.date(from: time, mode: .time), time)
        let hm = calendar.dateComponents([.hour, .minute], from: t)
        var parts = calendar.dateComponents([.year, .month, .day], from: day)
        parts.hour = hm.hour
        parts.minute = hm.minute
        return try XCTUnwrap(calendar.date(from: parts))
    }

    private func bound(_ text: String?) -> Date? {
        SelectBoxDateValue.date(from: text, mode: .time)
    }

    func testEveryTimeBoundsRowOnTheRangeAndClamp() throws {
        let v = try vectors()
        XCTAssertEqual(v.timeBounds.count, 8)
        for day in try days() {
            for row in v.timeBounds {
                let picked = try at(row.pick, on: day)
                let settled = SelectBoxDateValue.clampTime(picked, minimum: bound(row.minimumDate), maximum: bound(row.maximumDate))
                XCTAssertEqual(SelectBoxDateValue.string(from: settled, mode: .time), row.value, "\(row) on \(day)")
                XCTAssertTrue(calendar.isDate(settled, inSameDayAs: day), "\(row)")
            }
        }
    }

    /// The SwiftUI SelectBox: where a pick comes to rest (SelectBoxView.settle, what its onChange applies before
    /// it reports), the value it reports, and the picker's range holding that pick.
    func testEveryTimeBoundsRowOnTheSwiftUIBox() throws {
        let v = try vectors()
        for day in try days() {
            for row in v.timeBounds {
                let min = bound(row.minimumDate), max = bound(row.maximumDate)
                let settled = SelectBoxView.settle(try at(row.pick, on: day), mode: .time, minimum: min, maximum: max)
                XCTAssertEqual(SelectBoxView.labelAndValue(settled, mode: .time, dateStringFormat: "H:mm").value, row.value, "\(row)")
                let range = SelectBoxView.pickerBounds(mode: .time, minimum: min, maximum: max, on: settled)
                if let lower = range.minimum { XCTAssertLessThanOrEqual(lower, settled, "\(row)") }
                if let upper = range.maximum { XCTAssertGreaterThanOrEqual(upper, settled, "\(row)") }
                // a range over midnight holds nothing; any other row holds at least one side
                XCTAssertEqual(range.minimum == nil && range.maximum == nil, min != nil && max != nil && min! > max!, "\(row)")
            }
        }
    }

    /// UIKit's SJUISelectBox made from its attributes: a pick (selectedDate, which goes through didPickDate) and
    /// the range its sheet opens with.
    func testEveryTimeBoundsRowOnUIKitsSelectBox() throws {
        let v = try vectors()
        for day in try days() {
            for row in v.timeBounds {
                var attr: [String: Any] = ["type": "SelectBox", "id": "box", "selectItemType": "Date", "datePickerMode": "time"]
                if let min = row.minimumDate { attr["minimumDate"] = min }
                if let max = row.maximumDate { attr["maximumDate"] = max }
                let box = SJUISelectBox(attr: JSON(attr))
                box.selectedDate = try at(row.pick, on: day)
                let settled = try XCTUnwrap(box.selectedDate)
                XCTAssertEqual(SelectBoxDateValue.string(from: settled, mode: .time), row.value, "\(row)")
                let range = box.pickerBounds(on: settled)
                if let lower = range.minimum { XCTAssertLessThanOrEqual(lower, settled, "\(row)") }
                if let upper = range.maximum { XCTAssertGreaterThanOrEqual(upper, settled, "\(row)") }
            }
        }
    }

    func testTimeBoundsAreTheSameInEveryLanguageAndClock() throws {
        let v = try vectors()
        let locales = ["ja_JP", "en_US", "en_GB", "ja_JP@calendar=japanese"].map(Locale.init(identifier:))
        let day = try days()[0]
        for row in v.timeBounds {
            let settled = SelectBoxView.settle(try at(row.pick, on: day), mode: .time, minimum: bound(row.minimumDate), maximum: bound(row.maximumDate))
            for locale in locales {
                XCTAssertEqual(SelectBoxView.labelAndValue(settled, mode: .time, dateStringFormat: "h:mm a", locale: locale).value, row.value,
                               "\(row) in \(locale.identifier)")
            }
        }
    }

    func testTheTimeRangeIsPutOnTheDayBeingPickedAgainWhenTheDayChanges() throws {
        let min = bound("22:00"), max = bound("23:30")
        for day in try days() + [try date([2000, 1, 1, 0, 0])] {
            let range = SelectBoxView.pickerBounds(mode: .time, minimum: min, maximum: max, on: try at("12:00", on: day))
            let lower = try XCTUnwrap(range.minimum), upper = try XCTUnwrap(range.maximum)
            XCTAssertTrue(calendar.isDate(lower, inSameDayAs: day))
            XCTAssertTrue(calendar.isDate(upper, inSameDayAs: day))
            XCTAssertEqual(calendar.dateComponents([.hour, .minute], from: lower), DateComponents(hour: 22, minute: 0))
            XCTAssertEqual(calendar.dateComponents([.hour, .minute], from: upper), DateComponents(hour: 23, minute: 30))
        }
        // one side alone: the other end is the day's start or end
        let day = try days()[0]
        let onlyMin = SelectBoxView.pickerBounds(mode: .time, minimum: min, maximum: nil, on: day)
        XCTAssertEqual(calendar.dateComponents([.hour, .minute], from: try XCTUnwrap(onlyMin.maximum)), DateComponents(hour: 23, minute: 59))
        let onlyMax = SelectBoxView.pickerBounds(mode: .time, minimum: nil, maximum: max, on: day)
        XCTAssertEqual(try XCTUnwrap(onlyMax.minimum), calendar.startOfDay(for: day))
    }

    func testADateAndADateAndTimeKeepTheirBoundsAsDeclared() throws {
        let min = try date([2026, 1, 31, 22, 0]), max = try date([2026, 2, 1, 1, 0])
        for m in [SelectBoxView.DatePickerMode.date, .dateTime] {
            let range = SelectBoxView.pickerBounds(mode: m, minimum: min, maximum: max, on: try date([2026, 12, 13, 0, 0]))
            XCTAssertEqual(range.minimum, min)
            XCTAssertEqual(range.maximum, max)
            let picked = try date([2026, 3, 1, 0, 0])
            XCTAssertEqual(SelectBoxView.settle(picked, mode: m, minimum: min, maximum: max), picked)
        }
    }
}
