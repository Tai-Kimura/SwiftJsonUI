//
//  ViewPress.swift
//  SwiftJsonUI
//
//  The press animation on an onClick View (`animate` / `animation`; the design
//  2026-12-24 button-press-animation §3.4 iOS, candidate D).
//
//  A View that moves when pressed is a SwiftUI Button whose label is the node
//  (its padding, frame, background, clip and border) and whose style draws the
//  press from `configuration.isPressed`:
//
//  - the shrink is `scaleEffect` on the whole label, drawing only: the touch
//    area stays the unshrunk frame;
//  - the background fades: the background slot of a moving View is
//    `pressBackground(base:pressed:)`, which reads the pressed state and the
//    opacity from the environment the style hands down; while pressed,
//    `tapBackground` takes the background's place and fades with it.
//
//  Measured (the probe PressAnimationProbe, 12-24): a child that handles its
//  own touch (an onTapGesture child, a Button, a Toggle, a Dynamic child)
//  wins it, so the parent neither moves nor taps, with no change to the
//  child; a child that does not (a Label, a coloured box, an image, a nested
//  stack) presses the parent; a drag in a scroll view scrolls.
//
//  A View that writes neither animate nor animation, and an app whose View
//  default is false, is generated and built as before (onTapGesture), so
//  nothing changes for them.
//

import SwiftUI

private struct JsonUIPressOpacityKey: EnvironmentKey {
    static let defaultValue: Double = 1
}

extension EnvironmentValues {
    /// The opacity the background of a pressed moving View is drawn at (1 at
    /// rest); set by the moving View's style, read by `pressBackground`.
    public var jsonUIPressOpacity: Double {
        get { self[JsonUIPressOpacityKey.self] }
        set { self[JsonUIPressOpacityKey.self] = newValue }
    }
}

/// The style of a moving View: the whole label shrinks, and the pressed state
/// and the background opacity go down to `pressBackground`.
public struct ViewPressStyle: ButtonStyle {
    let press: ResolvedPressAnimation?

    /// `press` nil: the node does not move (a shut tap gate, `none`): the label
    /// is drawn at rest, and a pressed colour still shows (`jsonUIPressed`).
    public init(press: ResolvedPressAnimation?) {
        self.press = press
    }

    public func makeBody(configuration: Configuration) -> some View {
        ViewPressStyleBody(label: configuration.label, isPressed: configuration.isPressed, press: press)
    }
}

private struct ViewPressStyleBody<Label: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let label: Label
    let isPressed: Bool
    let press: ResolvedPressAnimation?

    var body: some View {
        let frame = press?.frame(pressed: isPressed, reduceMotion: reduceMotion) ?? .rest
        label
            .environment(\.jsonUIPressed, isPressed)
            .environment(\.jsonUIPressOpacity, frame.backgroundOpacity)
            .scaleEffect(frame.scale)
            .animation(frame.animation, value: isPressed)
    }
}

/// The background slot of a moving View: `base` (or nothing), `pressed` in its
/// place while pressed if there is one, at the opacity the style hands down.
public struct PressBackground: ViewModifier {
    @Environment(\.jsonUIPressed) private var isPressed
    @Environment(\.jsonUIPressOpacity) private var opacity
    let base: Color?
    let pressed: Color?

    public init(base: Color?, pressed: Color? = nil) {
        self.base = base
        self.pressed = pressed
    }

    public func body(content: Content) -> some View {
        content.background((isPressed ? (pressed ?? base) : base).map { $0.opacity(opacity) } ?? Color.clear)
    }
}

/// The fill of an empty moving View that paints its background as content
/// (`Rectangle().fill`, the leaf contract), faded while pressed.
public struct PressFill: View {
    @Environment(\.jsonUIPressed) private var isPressed
    @Environment(\.jsonUIPressOpacity) private var opacity
    let base: Color?
    let pressed: Color?

    public init(base: Color?, pressed: Color? = nil) {
        self.base = base
        self.pressed = pressed
    }

    public var body: some View {
        Rectangle().fill(((isPressed ? (pressed ?? base) : base) ?? Color.clear).opacity(opacity))
    }
}

/// How a moving View's Button is told to VoiceOver, after TapAccessibility's
/// shape: `button` and `combine` are what a Button is (one element named by
/// its content, a button); `unchanged` (a control inside) keeps each child an
/// element of its own and the node not a button.
public enum ViewPressAccessibility {
    case button
    case combine
    case unchanged
}

extension View {
    /// The background slot of a moving View (see `PressBackground`).
    public func pressBackground(base: Color?, pressed: Color? = nil) -> some View {
        modifier(PressBackground(base: base, pressed: pressed))
    }

    /// This node as a moving View: a Button with `ViewPressStyle`, its label
    /// the node with the whole frame a touch target. `animate` / `animation`
    /// are as written (nil: not written). `enabled` false (a canTap or
    /// userInteractionEnabled gate shut) keeps the node still and the Button
    /// `.disabled`, so a touch on it goes to the views around it as a shut
    /// tap's does today; inside, the parts keep the isEnabled they had
    /// outside (a shut tap does not grey what it holds).
    public func pressAnimatedTap(animate: Bool? = nil, animation: ButtonPressAnimation? = nil, enabled: Bool = true,
                                 accessibility: ViewPressAccessibility = .combine,
                                 action: @escaping () -> Void) -> some View {
        PressAnimatedTap(content: self, animate: animate, animation: animation, enabled: enabled,
                         accessibility: accessibility, action: action)
    }
}

private struct PressAnimatedTap<Content: View>: View {
    @Environment(\.isEnabled) private var outerEnabled
    let content: Content
    let animate: Bool?
    let animation: ButtonPressAnimation?
    let enabled: Bool
    let accessibility: ViewPressAccessibility
    let action: () -> Void

    var body: some View {
        let press = ButtonPress.resolve(animate: animate, animation: animation, canBeTapped: enabled,
                                        defaults: SwiftJsonUIConfiguration.shared.view)
        Button(action: action) {
            content.contentShape(Rectangle()).environment(\.isEnabled, outerEnabled)
        }
        .buttonStyle(ViewPressStyle(press: press))
        .disabled(!enabled)
        .modifier(ViewPressAccessibilityModifier(shape: accessibility))
    }
}

private struct ViewPressAccessibilityModifier: ViewModifier {
    let shape: ViewPressAccessibility
    func body(content: Content) -> some View {
        switch shape {
        case .button, .combine:
            content
        case .unchanged:
            content.accessibilityElement(children: .contain).accessibilityRemoveTraits(.isButton)
        }
    }
}
