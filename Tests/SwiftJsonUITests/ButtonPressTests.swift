//
//  ButtonPressTests.swift
//  SwiftJsonUITests
//
//  The press animation (ButtonPress.swift): the resolution of animate /
//  animation against the kind's defaults (the design 2026-12-24 §2.2), the
//  `animation` spellings, registered names and the one warning for a name
//  nothing registered, the legacy look (the Button before animate), reduce
//  motion, and what the Dynamic Button reads.
//

import XCTest
import SwiftUI
@testable import SwiftJsonUI

final class ButtonPressTests: XCTestCase {

    private let button = PressAnimationDefaults(pressAnimate: true, pressAnimation: .legacy)
    private let view = PressAnimationDefaults(pressAnimate: false, pressAnimation: .defaultScale)

    override func setUp() {
        super.setUp()
        ButtonPress.resetForTest()
    }

    override func tearDown() {
        ButtonPress.resetForTest()
        ButtonPress.warningSink = nil
        super.tearDown()
    }

    private func scaleFrames(_ scale: CGFloat, _ opacity: Double, _ duration: Double) -> ResolvedPressAnimation {
        let curve = Animation.easeOut(duration: duration / 1000)
        return .frames(pressed: ButtonPressFrame(scale: scale, backgroundOpacity: opacity, animation: curve),
                       released: ButtonPressFrame(scale: 1, backgroundOpacity: 1, animation: curve))
    }

    func testTheShippedDefaultsKeepTheLookAButtonAlwaysHad() {
        let config = SwiftJsonUIConfiguration.shared
        XCTAssertEqual(config.button.pressAnimate, true)
        XCTAssertEqual(config.button.pressAnimation, .legacy)
        XCTAssertEqual(config.view.pressAnimate, false)
        XCTAssertEqual(config.view.pressAnimation, .scale(scale: 0.95, opacity: 0.8, duration: 100))
    }

    func testAnimationSpellings() {
        XCTAssertNil(ButtonPressAnimation.from(json: nil))
        XCTAssertNil(ButtonPressAnimation.from(json: "@{press}")) // not read from a binding
        XCTAssertEqual(ButtonPressAnimation.from(json: "scale"), .scale())
        XCTAssertEqual(ButtonPressAnimation.from(json: "none"), ButtonPressAnimation.none)
        XCTAssertEqual(ButtonPressAnimation.from(json: "brand"), .named("brand"))
        // a JSONSerialization 1 / 0 is a number, not "not written" (an NSNumber a Bool cast also matches)
        let parsed = try! JSONSerialization.jsonObject(with: Data(#"{"type":"scale","scale":1,"opacity":0,"duration":0}"#.utf8))
        XCTAssertEqual(ButtonPressAnimation.from(json: parsed), .scale(scale: 1, opacity: 0, duration: 0))
        let whole = try! JSONSerialization.jsonObject(with: Data(#"{"type":"scale","scale":1.0,"opacity":1}"#.utf8))
        XCTAssertEqual(ButtonPressAnimation.from(json: whole), .scale(scale: 1, opacity: 1, duration: 100))
        XCTAssertEqual(ButtonPressAnimation.from(json: ["type": "scale", "scale": true]), .scale(), "a Bool is no number")
        // held in KotlinJsonUI's ranges: scale 0.5...1.5, opacity 0...1, duration 0...1000
        let wide = try! JSONSerialization.jsonObject(with: Data(#"{"type":"scale","scale":3,"opacity":-1,"duration":5000}"#.utf8))
        XCTAssertEqual(ButtonPressAnimation.from(json: wide), .scale(scale: 1.5, opacity: 0, duration: 1000))
        let narrow = try! JSONSerialization.jsonObject(with: Data(#"{"type":"scale","scale":0.1,"opacity":2,"duration":-5}"#.utf8))
        XCTAssertEqual(ButtonPressAnimation.from(json: narrow), .scale(scale: 0.5, opacity: 1, duration: 0))
        XCTAssertEqual(ButtonPressAnimation.from(json: ["type": "none"]), ButtonPressAnimation.none)
        XCTAssertEqual(ButtonPressAnimation.from(json: ["type": "scale", "scale": 0.9, "opacity": 0.7, "duration": 150]),
                       .scale(scale: 0.9, opacity: 0.7, duration: 150))
        XCTAssertEqual(ButtonPressAnimation.from(json: ["type": "scale", "scale": 0.9]),
                       .scale(scale: 0.9, opacity: 0.8, duration: 100))
        XCTAssertNil(ButtonPressAnimation.from(json: ["scale": 0.9])) // no type: the kind's default
    }

    func testResolution() {
        // neither written: the kind's default
        XCTAssertEqual(ButtonPress.resolve(animate: nil, animation: nil, defaults: button), .legacy)
        XCTAssertNil(ButtonPress.resolve(animate: nil, animation: nil, defaults: view))
        // animate false: nothing, whatever animation says
        XCTAssertNil(ButtonPress.resolve(animate: false, animation: .scale(), defaults: button))
        // animate true: the kind's default animation; animation written alone moves too
        XCTAssertEqual(ButtonPress.resolve(animate: true, animation: nil, defaults: button), .legacy)
        XCTAssertEqual(ButtonPress.resolve(animate: true, animation: nil, defaults: view), scaleFrames(0.95, 0.8, 100))
        XCTAssertEqual(ButtonPress.resolve(animate: nil, animation: .scale(scale: 0.9, opacity: 0.7, duration: 150), defaults: view),
                       scaleFrames(0.9, 0.7, 150))
        XCTAssertNil(ButtonPress.resolve(animate: true, animation: ButtonPressAnimation.none, defaults: button))
    }

    func testANodeThatCannotBeTappedDoesNotMoveWhereEitherIsWritten() {
        XCTAssertNil(ButtonPress.resolve(animate: true, animation: nil, canBeTapped: false, defaults: button))
        XCTAssertNil(ButtonPress.resolve(animate: nil, animation: .scale(), canBeTapped: false, defaults: button))
        // writing neither: drawn as it always was (an iOS Button keeps its press look)
        XCTAssertEqual(ButtonPress.resolve(animate: nil, animation: nil, canBeTapped: false, defaults: button), .legacy)
        // the gate is the written Button's only: an app whose default is a scale still shrinks a Button that
        // writes neither while canTap is false (as the iOS Button always shrank; the web differs, see the plan §5)
        let appDefault = PressAnimationDefaults(pressAnimate: true, pressAnimation: .scale())
        XCTAssertNotNil(ButtonPress.resolve(animate: nil, animation: nil, canBeTapped: false, defaults: appDefault))
    }

    func testARegisteredNameDrawsItsFrames() {
        SwiftJsonUIConfiguration.shared.registerPressAnimation("brand") { phase in
            phase == .pressed ? ButtonPressFrame(scale: 1.05, backgroundOpacity: 0.5) : .rest
        }
        XCTAssertEqual(ButtonPress.resolve(animate: nil, animation: .named("brand"), defaults: view),
                       .frames(pressed: ButtonPressFrame(scale: 1.05, backgroundOpacity: 0.5), released: .rest))
    }

    func testANameNothingRegisteredIsLoggedOnceAndDrawsTheDefault() {
        var warnings: [String] = []
        ButtonPress.warningSink = { warnings.append($0) }
        for _ in 0..<3 {
            XCTAssertEqual(ButtonPress.resolve(animate: nil, animation: .named("nope"), defaults: button), .legacy)
        }
        XCTAssertEqual(ButtonPress.resolve(animate: nil, animation: .named("other"), defaults: view), scaleFrames(0.95, 0.8, 100))
        XCTAssertEqual(warnings.count, 2, "\(warnings)")
        XCTAssertTrue(warnings[0].contains("\"nope\" is not registered"), warnings[0])
        // a default that names nothing registered: the built-in shrink
        let namedDefault = PressAnimationDefaults(pressAnimate: true, pressAnimation: .named("missing"))
        XCTAssertEqual(ButtonPress.resolve(animate: nil, animation: nil, defaults: namedDefault), scaleFrames(0.95, 0.8, 100))
    }

    func testTheLegacyLookAndReduceMotion() {
        let legacy = ResolvedPressAnimation.legacy
        XCTAssertEqual(legacy.frame(pressed: true, reduceMotion: false), ButtonPressFrame(scale: 0.95, backgroundOpacity: 0.8))
        XCTAssertEqual(legacy.frame(pressed: false, reduceMotion: false), .rest)
        // reduce motion stops the shrink and keeps the fade, the legacy look too
        XCTAssertEqual(legacy.frame(pressed: true, reduceMotion: true), ButtonPressFrame(scale: 1, backgroundOpacity: 0.8))
        let scaled = scaleFrames(0.9, 0.7, 150).frame(pressed: true, reduceMotion: true)
        XCTAssertEqual(scaled.scale, 1)
        XCTAssertEqual(scaled.backgroundOpacity, 0.7)
    }

    #if DEBUG
    private func component(_ json: String) throws -> DynamicComponent {
        try JSONDecoder().decode(DynamicComponent.self, from: Data(json.utf8))
    }

    func testTheDynamicButtonReadsAnimateAnimationAndTheTapGates() throws {
        var press = ButtonConverter.pressInputs(try component(#"{"type":"Button","text":"Go"}"#), data: [:])
        XCTAssertNil(press.animate)
        XCTAssertNil(press.animation)
        XCTAssertTrue(press.enabled)

        press = ButtonConverter.pressInputs(
            try component(#"{"type":"Button","text":"Go","animate":true,"animation":{"type":"scale","scale":0.9}}"#), data: [:])
        XCTAssertEqual(press.animate, true)
        XCTAssertEqual(press.animation, .scale(scale: 0.9, opacity: 0.8, duration: 100))

        press = ButtonConverter.pressInputs(try component(#"{"type":"Button","text":"Go","animation":"none"}"#), data: [:])
        XCTAssertEqual(press.animation, ButtonPressAnimation.none)

        for gate in [#""canTap":false"#, #""userInteractionEnabled":false"#, #""canTap":"@{ok}""#] {
            press = ButtonConverter.pressInputs(
                try component(#"{"type":"Button","text":"Go","animate":true,\#(gate)}"#), data: ["ok": false])
            XCTAssertFalse(press.enabled, gate)
        }
        press = ButtonConverter.pressInputs(
            try component(#"{"type":"Button","text":"Go","animate":true,"canTap":"@{ok}"}"#), data: ["ok": true])
        XCTAssertTrue(press.enabled)
    }
    #endif
}
