//
//  JsonUINumberVectorsTests.swift
//  SwiftJsonUITests
//
//  JsonUINumber against jsonui-cli's shared/core/numeric_string_vectors.json,
//  copied byte-identical into Fixtures (CI compares the copy with the pinned
//  ref): the cases jsonui-cli's codegen and validator and KotlinJsonUI's
//  Dynamic read a numeric string by.
//

import XCTest
@testable import SwiftJsonUI

final class JsonUINumberVectorsTests: XCTestCase {

    private func vectors() throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: TestFixtures.loadJSON(named: "numeric_string_vectors")) as? [String: Any])
    }

    func testThePatternIsTheSharedOne() throws {
        XCTAssertEqual(try vectors()["pattern"] as? String, JsonUINumber.pattern)
    }

    func testEveryAcceptedStringReadsAsItsNumber() throws {
        let cases = try XCTUnwrap(try vectors()["accept"] as? [[String: Any]])
        XCTAssertGreaterThanOrEqual(cases.count, 8)
        for c in cases {
            let s = try XCTUnwrap(c["string"] as? String)
            let n = try XCTUnwrap((c["number"] as? NSNumber)?.doubleValue)
            XCTAssertEqual(JsonUINumber.parse(s), n, s)
            XCTAssertEqual(JsonUINumber.of(s), n, s)
            // the generated AttrCoerce reads the same way
            XCTAssertEqual(AttrCoerce.number(s), n, s)
        }
    }

    func testEveryRejectedStringIsNotANumber() throws {
        let cases = try XCTUnwrap(try vectors()["reject"] as? [String])
        XCTAssertGreaterThanOrEqual(cases.count, 20)
        for s in cases {
            XCTAssertNil(JsonUINumber.parse(s), s)
            XCTAssertNil(AttrCoerce.number(s), s)
        }
    }

    func testANumberIsItselfAndABoolIsNotANumber() {
        XCTAssertEqual(JsonUINumber.of(2), 2)
        XCTAssertEqual(JsonUINumber.of(1.5), 1.5)
        XCTAssertEqual(JsonUINumber.of(NSNumber(value: 3)), 3)
        XCTAssertNil(JsonUINumber.of(true))
        XCTAssertNil(JsonUINumber.of(nil))
    }
}
