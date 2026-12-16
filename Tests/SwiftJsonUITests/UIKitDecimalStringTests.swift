//
//  UIKitDecimalStringTests.swift
//  SwiftJsonUITests
//
//  The UIKit runtime reads a number written as a string (10.48.0; ticket
//  jui-string-number-attributes-read-as-numbers): SwiftyJSON's cgFloat reads a
//  decimal string by JsonUINumber, through Double, and a paddings / margins /
//  edgeInset array is read item by item, so one string item no longer drops
//  the whole array.
//

import XCTest
@testable import SwiftJsonUI

final class UIKitDecimalStringTests: XCTestCase {

    func testCgFloatReadsADecimalStringAndNothingElse() {
        XCTAssertEqual(JSON("1.5").cgFloat, 1.5)
        XCTAssertEqual(JSON("-3").cgFloat, -3)
        XCTAssertEqual(JSON("007").cgFloat, 7)
        for s in [" 2 ", "1e3", "NaN", ".5", "1.5px", "matchParent", ""] {
            XCTAssertNil(JSON(s).cgFloat, s)
            XCTAssertEqual(JSON(s).cgFloatValue, 0, s)
        }
    }

    func testCgFloatReadsANumberThroughDouble() {
        XCTAssertEqual(JSON(1.1).cgFloat, CGFloat(1.1))
        XCTAssertEqual(JSON(2).cgFloat, 2)
        // a Bool reads 1 / 0, as before
        XCTAssertEqual(JSON(true).cgFloat, 1)
    }

    func testSizeReadsADecimalStringAndKeepsItsKeywords() {
        XCTAssertEqual(UIViewDisposure.sizeFrom(attr: JSON("100")), 100)
        XCTAssertEqual(UIViewDisposure.sizeFrom(attr: JSON("matchParent")), UILayoutConstraintInfo.LayoutParams.matchParent.rawValue)
        XCTAssertNil(UIViewDisposure.sizeFrom(attr: JSON("100px")))
    }

    func testAnArrayWithAStringItemIsReadItemByItem() {
        XCTAssertEqual(UIViewDisposure.lengthsFrom(attr: JSON(["8", 16])), [8, 16])
        XCTAssertNil(UIViewDisposure.lengthsFrom(attr: JSON(["8", "auto"])))
        XCTAssertNil(UIViewDisposure.lengthsFrom(attr: JSON("8")))
        XCTAssertEqual(UIViewDisposure.paddingsFrom(attr: JSON(["paddings": ["8", 16]])), [8, 16, 8, 16])
        XCTAssertEqual(UIViewDisposure.marginsFrom(attr: JSON(["margins": ["1.5"]])), [1.5, 1.5, 1.5, 1.5])
        XCTAssertEqual(UIViewDisposure.paddingsFrom(attr: JSON(["paddings": "4"])), [4, 4, 4, 4])
    }
}
