//
//  ViewPressTests.swift
//  SwiftJsonUITests
//
//  Which Dynamic nodes are moving Views (ViewPress.swift, candidate D): an
//  onClick View (as drawn: an HStack or a VStack is one) this runtime attaches a tap to, that writes
//  animate (not false) or animation, or writes neither in an app whose View
//  default moves. Everything else keeps today's tap (onTapGesture).
//

import XCTest
import SwiftUI
@testable import SwiftJsonUI

final class ViewPressTests: XCTestCase {

    #if DEBUG
    private var keptView = SwiftJsonUIConfiguration.shared.view

    override func setUp() {
        super.setUp()
        keptView = SwiftJsonUIConfiguration.shared.view
    }

    override func tearDown() {
        SwiftJsonUIConfiguration.shared.view = keptView
        super.tearDown()
    }

    private func moves(_ json: String, data: [String: Any] = [:]) throws -> Bool {
        let component = try JSONDecoder().decode(DynamicComponent.self, from: Data(json.utf8))
        return DynamicEventHelper.pressMoves(component, data: data)
    }

    func testAnOnClickViewThatWritesAnimateOrAnimationMoves() throws {
        XCTAssertTrue(try moves(#"{"type":"View","onClick":"@{go}","animate":true}"#))
        XCTAssertTrue(try moves(#"{"type":"View","onClick":"@{go}","animation":"scale"}"#))
        XCTAssertTrue(try moves(#"{"type":"View","onClick":"@{go}","animation":{"type":"scale","scale":0.9}}"#))
    }

    func testEverythingElseKeepsTodaysTap() throws {
        XCTAssertFalse(try moves(#"{"type":"View","onClick":"@{go}"}"#))
        XCTAssertFalse(try moves(#"{"type":"View","onClick":"@{go}","animate":false,"animation":"scale"}"#))
        // animation none is today's View (KotlinJsonUI and kjui alike)
        XCTAssertFalse(try moves(#"{"type":"View","onClick":"@{go}","animation":"none"}"#))
        XCTAssertFalse(try moves(#"{"type":"View","onClick":"@{go}","animation":{"type":"none"}}"#))
        XCTAssertFalse(try moves(#"{"type":"View","onClick":"@{go}","animate":true,"animation":"none"}"#))
        XCTAssertFalse(try moves(#"{"type":"View","animate":true}"#), "no onClick: no tap to move")
        XCTAssertFalse(try moves(#"{"type":"View","onClick":"","animate":true}"#), "a blank handler is no tap")
        XCTAssertFalse(try moves(#"{"type":"View","onClick":"@{go}","animate":true,"enabled":false}"#))
        XCTAssertFalse(try moves(#"{"type":"View","onClick":"@{go}","animate":true,"canTap":false}"#))
        XCTAssertFalse(try moves(#"{"type":"View","onClick":"@{go}","animate":true,"userInteractionEnabled":false}"#), "a tap shut by a literal is no tap")
        XCTAssertFalse(try moves(#"{"type":"View","onClick":"@{go}","animate":true,"canTap":"@{ok}"}"#, data: ["ok": false]))
        XCTAssertFalse(try moves(#"{"type":"Label","text":"a","onClick":"@{go}","animate":true}"#))
        XCTAssertFalse(try moves(#"{"type":"Image","onClick":"@{go}","animate":true}"#))
        XCTAssertFalse(try moves(#"{"type":"SafeAreaView","onClick":"@{go}","animate":true}"#), "animate is declared on View only")
    }

    func testTheViewDefaultMovesAViewThatWritesNeither() throws {
        SwiftJsonUIConfiguration.shared.view = PressAnimationDefaults(pressAnimate: true, pressAnimation: .defaultScale)
        XCTAssertTrue(try moves(#"{"type":"View","onClick":"@{go}"}"#))
        XCTAssertFalse(try moves(#"{"type":"View","onClick":"@{go}","animate":false}"#))
        XCTAssertFalse(try moves(#"{"type":"View"}"#))
    }

    func testTheResolutionThePressStyleDraws() {
        let view = PressAnimationDefaults(pressAnimate: false, pressAnimation: .defaultScale)
        // a moving View writes animate or animation; a shut gate draws it still
        XCTAssertNotNil(ButtonPress.resolve(animate: true, animation: nil, canBeTapped: true, defaults: view))
        XCTAssertNil(ButtonPress.resolve(animate: true, animation: nil, canBeTapped: false, defaults: view))
        XCTAssertNil(ButtonPress.resolve(animate: nil, animation: ButtonPressAnimation.none, canBeTapped: true, defaults: view))
    }
    #endif
}
