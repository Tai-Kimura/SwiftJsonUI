//
//  DynamicStringNumberTests.swift
//  SwiftJsonUITests
//
//  A number written as a string in a layout ("1.5") reads as that number on
//  the SwiftUI Dynamic path, and only a decimal does (JsonUINumber; jsonui-cli
//  ticket jui-string-number-attributes-read-as-numbers). Before 10.48.0 each
//  reader here did one of three things with "1.5": dropped it (an array of
//  paddings lost the element, so the remaining values moved to other edges),
//  read it loosely (Double(String): "1e3" was 1000, " 2 " was 2 after trimming),
//  or threw — decodeIfPresent(CGFloat.self) on a string failed the whole
//  component, so a child became the decode-error placeholder and a root layout
//  did not load.
//

import XCTest
import SwiftUI
@testable import SwiftJsonUI

#if DEBUG
final class DynamicStringNumberTests: XCTestCase {

    private let notNumbers = [" 2 ", "1e3", "NaN", "Infinity", ".5", "1.", "+1", "1.5f", "1,5", "", "@{x}"]

    private func component(_ dict: [String: Any]) throws -> DynamicComponent {
        let data = try JSONSerialization.data(withJSONObject: dict)
        return try JSONDecoder().decode(DynamicComponent.self, from: data)
    }

    // MARK: - The one reading

    func testANumberOrADecimalStringIsANumberAndNothingLooserIs() {
        XCTAssertEqual(DynamicDecodingHelper.number(1.5), 1.5)
        XCTAssertEqual(DynamicDecodingHelper.number(8), 8)
        XCTAssertEqual(DynamicDecodingHelper.number("1.5"), 1.5)
        XCTAssertEqual(DynamicDecodingHelper.number(AnyCodable("1.5")), 1.5)
        XCTAssertNil(DynamicDecodingHelper.number(true))
        for s in notNumbers {
            XCTAssertNil(DynamicDecodingHelper.number(s), s)
        }
    }

    // MARK: - Arrays and edge values

    func testAStringElementKeepsItsPlaceInAnArray() {
        // [top, right, bottom, left]: "2" used to drop, leaving three values.
        XCTAssertEqual(DynamicDecodingHelper.anyCodableToFloatArray(AnyCodable([1, "2", 3, 4.5])), [1, 2, 3, 4.5])
        XCTAssertEqual(DynamicDecodingHelper.anyCodableToFloatArray(AnyCodable("1.5")), [1.5])
        XCTAssertNil(DynamicDecodingHelper.anyCodableToFloatArray(AnyCodable("1e3")))
    }

    func testPaddingsWrittenAsStringsPad() throws {
        let c = try component(["type": "View", "paddings": ["1.5", "2"]])
        let insets = DynamicHelpers.getPadding(from: c)
        XCTAssertEqual(insets.top, 1.5)
        XCTAssertEqual(insets.leading, 2)
        XCTAssertEqual(insets.bottom, 1.5)
        XCTAssertEqual(insets.trailing, 2)
    }

    func testACollectionsInsetsReadEachDecimalPart() {
        let insets = DynamicDecodingHelper.insetsFromAnyCodable(AnyCodable("1.5|2"))
        XCTAssertEqual(insets?.top, 1.5)
        XCTAssertEqual(insets?.leading, 2)
        XCTAssertNil(DynamicDecodingHelper.insetsFromAnyCodable(AnyCodable("1e3|2")))
    }

    // MARK: - Number-typed fields no longer fail the component

    func testNumberFieldsWrittenAsStringsDecode() throws {
        let c = try component([
            "type": "Collection",
            "insetHorizontal": "1.5",
            "iconSize": "24",
            "hintFontSize": "13.5",
            "minuteInterval": "15",
            "locations": ["0", 0.5, "1"],
            "alpha": "0.5",
        ])
        XCTAssertEqual(c.insetHorizontal, 1.5)
        XCTAssertEqual(c.iconSize, 24)
        XCTAssertEqual(c.hintFontSize, 13.5)
        XCTAssertEqual(c.minuteInterval, 15)
        XCTAssertEqual(c.locations, [0, 0.5, 1])
        XCTAssertEqual(c.alpha, 0.5)
    }

    func testAStringThatIsNotADecimalIsAbsentNotADecodeFailure() throws {
        let c = try component([
            "type": "Collection",
            "insetHorizontal": "1e3",
            "iconSize": " 24 ",
            "minuteInterval": "15.5",
        ])
        XCTAssertNil(c.insetHorizontal)
        XCTAssertNil(c.iconSize)
        XCTAssertNil(c.minuteInterval, "15.5 is not a whole number")
    }

    func testAChildWithAStringNumberIsNotTheDecodeErrorPlaceholder() throws {
        let root = try component([
            "type": "View",
            "child": [["type": "Collection", "insetHorizontal": "8"]],
        ])
        let child = try XCTUnwrap(root.childComponents?.first)
        XCTAssertNotEqual(child.type, DynamicDecodingHelper.decodeErrorType)
        XCTAssertEqual(child.insetHorizontal, 8)
    }

    // MARK: - Weight

    func testAWeightStringWeighsOnlyWhenItIsADecimal() throws {
        XCTAssertEqual(DynamicHelpers.resolveWeight(from: try component(["type": "View", "weight": "2"]), data: [:]), 2)
        XCTAssertNil(DynamicHelpers.resolveWeight(from: try component(["type": "View", "weight": " 2 "]), data: [:]))
        XCTAssertNil(DynamicHelpers.resolveWeight(from: try component(["type": "View", "weight": "1e3"]), data: [:]))
    }
}
#endif
