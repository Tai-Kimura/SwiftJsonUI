//
//  ButtonPress.swift
//  SwiftJsonUI
//
//  The press animation — `animate` / `animation` on a Button and an onClick
//  View (jsonui-cli attribute_definitions; the design 2026-12-24
//  button-press-animation §2.2, §2.4, §4).
//
//  While pressed the node shrinks (`scale`) and its background fades to
//  `opacity` of itself; reduce motion keeps the fade and the colours and stops
//  the shrink. `.legacy` is the Button's look before animate existed (a 0.95
//  shrink with no animation of its own, the background at 0.8), the iOS
//  Button's default, so an app that writes nothing sees no change.
//
//  Resolution (the same on every platform):
//  - animate false: nothing moves (animation is not read)
//  - animate true, or animation written alone: the animation written, else the
//    kind's default animation (`SwiftJsonUIConfiguration.shared.button` /
//    `.view`); `none` moves nothing
//  - neither written: the kind's default animate and animation
//  - a node that cannot be tapped (canTap or userInteractionEnabled false)
//    where either is written: nothing moves
//

import SwiftUI

/// A press animation: the built-in shrink, none, a name the app registered
/// (`SwiftJsonUIConfiguration.shared.registerPressAnimation`), or the Button's
/// look before animate existed.
public enum ButtonPressAnimation: Equatable {
    /// Shrinks to `scale` and fades the background to `opacity` over
    /// `duration` milliseconds (ease-out).
    case scale(scale: CGFloat = 0.95, opacity: Double = 0.8, duration: Double = 100)
    case none
    case named(String)
    /// The iOS Button's look before animate: a 0.95 shrink with no animation
    /// of its own and the background at 0.8.
    case legacy

    public static let defaultScale: ButtonPressAnimation = .scale()

    /// The value of an `animation` attribute: "scale", "none", a registered
    /// name, or `{type, scale, opacity, duration}`. nil for nothing written; a
    /// value of no known shape is the kind's default (nil).
    public static func from(json value: Any?) -> ButtonPressAnimation? {
        switch value {
        case let name as String:
            let trimmed = name.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("@{") { return nil }
            if trimmed == "scale" { return .defaultScale }
            if trimmed == "none" { return ButtonPressAnimation.none }
            return .named(trimmed)
        case let object as [String: Any]:
            switch object["type"] as? String {
            case "none": return ButtonPressAnimation.none
            case "scale":
                // JsonUINumber: a JSONSerialization 1 / 0 is an NSNumber that `is Bool` also
                // matches, so a plain cast took `scale: 1` for "not written". Each value is held
                // in the range KotlinJsonUI holds it in (scale 0.5...1.5, opacity 0...1,
                // duration 0...1000 ms).
                func number(_ key: String, _ range: ClosedRange<Double>) -> Double? {
                    JsonUINumber.of(object[key]).map { min(max($0, range.lowerBound), range.upperBound) }
                }
                return .scale(scale: CGFloat(number("scale", 0.5...1.5) ?? 0.95),
                              opacity: number("opacity", 0...1) ?? 0.8,
                              duration: number("duration", 0...1000) ?? 100)
            default: return nil // the validator names an object without its type
            }
        default:
            return nil
        }
    }
}

/// Whether the node is pressed, for a registered press animation.
public enum ButtonPressPhase: Equatable {
    case pressed
    case released
}

/// What a press animation draws in one phase.
public struct ButtonPressFrame: Equatable {
    public var scale: CGFloat
    /// The background's opacity (the tap colour while pressed, if any).
    public var backgroundOpacity: Double
    /// How the node moves into this frame; nil moves at once.
    public var animation: Animation?

    public init(scale: CGFloat = 1, backgroundOpacity: Double = 1, animation: Animation? = nil) {
        self.scale = scale
        self.backgroundOpacity = backgroundOpacity
        self.animation = animation
    }

    public static let rest = ButtonPressFrame()
}

/// The defaults of one kind (Button or View): whether a node that writes
/// neither animate nor animation moves, and how.
public struct PressAnimationDefaults {
    public var pressAnimate: Bool
    public var pressAnimation: ButtonPressAnimation

    public init(pressAnimate: Bool, pressAnimation: ButtonPressAnimation) {
        self.pressAnimate = pressAnimate
        self.pressAnimation = pressAnimation
    }
}

/// A resolved press animation: the frames it draws, or the legacy look.
public enum ResolvedPressAnimation: Equatable {
    case frames(pressed: ButtonPressFrame, released: ButtonPressFrame)
    case legacy

    public func frame(pressed: Bool, reduceMotion: Bool) -> ButtonPressFrame {
        var frame: ButtonPressFrame
        switch self {
        case .legacy:
            frame = pressed ? ButtonPressFrame(scale: 0.95, backgroundOpacity: 0.8) : .rest
        case let .frames(p, r):
            frame = pressed ? p : r
        }
        if reduceMotion { frame.scale = 1 } // the shrink stops; the fade and the colours stay
        return frame
    }
}

public enum ButtonPress {
    private static var registry: [String: (ButtonPressPhase) -> ButtonPressFrame] = [:]
    private static var warned = Set<String>()
    private static let lock = NSLock()

    /// Test hook (@testable): receives the warning for a name nothing registered.
    static var warningSink: ((String) -> Void)?

    static func register(_ name: String, _ frame: @escaping (ButtonPressPhase) -> ButtonPressFrame) {
        lock.lock(); registry[name] = frame; lock.unlock()
    }

    static func registered(_ name: String) -> ((ButtonPressPhase) -> ButtonPressFrame)? {
        lock.lock(); defer { lock.unlock() }
        return registry[name]
    }

    /// Test hook (@testable): forget the registered names and the names warned about.
    static func resetForTest() {
        lock.lock(); registry.removeAll(); warned.removeAll(); lock.unlock()
    }

    /// Once per name, in every build: a name in a layout that nothing
    /// registered draws the kind's default instead.
    private static func warnUnregistered(_ name: String) {
        lock.lock()
        let first = warned.insert(name).inserted
        lock.unlock()
        guard first else { return }
        let message = "animation \"\(name)\" is not registered (SwiftJsonUIConfiguration.shared.registerPressAnimation): the node uses its default animation"
        warningSink?(message)
        Logger.log(message)
    }

    /// The press animation of a node (§2.2): nil when it does not move.
    ///
    /// - Parameters:
    ///   - animate: the node's `animate`, nil when not written
    ///   - animation: the node's `animation`, nil when not written
    ///   - canBeTapped: false when canTap or userInteractionEnabled is false;
    ///     read only where animate or animation is written (a node that writes
    ///     neither is drawn as it always was)
    ///   - defaults: the kind's defaults
    public static func resolve(animate: Bool?, animation: ButtonPressAnimation?,
                               canBeTapped: Bool = true,
                               defaults: PressAnimationDefaults) -> ResolvedPressAnimation? {
        let written = animate != nil || animation != nil
        if written && !canBeTapped { return nil }
        if animate == false { return nil }
        if !written && !defaults.pressAnimate { return nil }
        return spec(animation ?? defaults.pressAnimation, defaults: defaults, fallBack: true)
    }

    private static func spec(_ animation: ButtonPressAnimation, defaults: PressAnimationDefaults,
                             fallBack: Bool) -> ResolvedPressAnimation? {
        switch animation {
        case .none:
            return nil
        case .legacy:
            return .legacy
        case let .scale(scale, opacity, duration):
            let curve = Animation.easeOut(duration: max(0, duration) / 1000)
            return .frames(pressed: ButtonPressFrame(scale: scale, backgroundOpacity: opacity, animation: curve),
                           released: ButtonPressFrame(scale: 1, backgroundOpacity: 1, animation: curve))
        case let .named(name):
            if let frame = registered(name) {
                return .frames(pressed: frame(.pressed), released: frame(.released))
            }
            warnUnregistered(name)
            if fallBack { return spec(defaults.pressAnimation, defaults: defaults, fallBack: false) }
            return spec(.defaultScale, defaults: defaults, fallBack: false)
        }
    }
}
