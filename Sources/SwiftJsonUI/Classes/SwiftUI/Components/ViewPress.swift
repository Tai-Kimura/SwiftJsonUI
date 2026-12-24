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

private struct JsonUIPressAnimationKey: EnvironmentKey {
    static let defaultValue: Animation? = nil
}

extension EnvironmentValues {
    /// The opacity the background of a pressed moving View is drawn at (1 at
    /// rest); set by the moving View's style, read by `pressBackground`.
    public var jsonUIPressOpacity: Double {
        get { self[JsonUIPressOpacityKey.self] }
        set { self[JsonUIPressOpacityKey.self] = newValue }
    }

    /// How a moving View's background moves into its pressed or resting look
    /// (nil: at once); set by the style, read by `pressBackground` / `PressFill`
    /// for the background alone, so nothing else in the node is animated.
    public var jsonUIPressAnimation: Animation? {
        get { self[JsonUIPressAnimationKey.self] }
        set { self[JsonUIPressAnimationKey.self] = newValue }
    }
}

/// The style of a moving View: the whole label shrinks, and the pressed state
/// and the background opacity go down to `pressBackground`.
public struct ViewPressStyle: ButtonStyle {
    let press: ResolvedPressAnimation?
    let pressBegan: (() -> Void)?
    let pressEnded: (() -> Void)?

    /// `press` nil: the node does not move (a shut tap gate, `none`): the label
    /// is drawn at rest, and a pressed colour still shows (`jsonUIPressed`).
    /// `pressBegan` is called as each press begins, `pressEnded` after each
    /// press ends and its action (if any) has run.
    public init(press: ResolvedPressAnimation?, pressBegan: (() -> Void)? = nil, pressEnded: (() -> Void)? = nil) {
        self.press = press
        self.pressBegan = pressBegan
        self.pressEnded = pressEnded
    }

    public func makeBody(configuration: Configuration) -> some View {
        ViewPressStyleBody(label: configuration.label, isPressed: configuration.isPressed, press: press)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed {
                    pressBegan?()
                } else {
                    // after the release has had its action (or none, released outside)
                    DispatchQueue.main.async { pressEnded?() }
                }
            }
    }
}

private struct ViewPressStyleBody<Label: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let label: Label
    let isPressed: Bool
    let press: ResolvedPressAnimation?

    var body: some View {
        let frame = press?.frame(pressed: isPressed, reduceMotion: reduceMotion) ?? .rest
        // The animation covers the shrink and the background's fade only: a
        // change the tap makes inside the node (its text, its layout) is drawn
        // at once, as on a View that does not move (the 2026-12-24 measurement:
        // `.animation(_:value:)` on the whole label faded a text change over
        // 100-300 ms after the release).
        label
            .environment(\.jsonUIPressed, isPressed)
            .environment(\.jsonUIPressOpacity, frame.backgroundOpacity)
            .environment(\.jsonUIPressAnimation, frame.animation)
            .animation(frame.animation) { $0.scaleEffect(frame.scale) }
    }
}

/// The background slot of a moving View: `base` (or nothing), `pressed` in its
/// place while pressed if there is one, at the opacity the style hands down.
public struct PressBackground: ViewModifier {
    @Environment(\.jsonUIPressed) private var isPressed
    @Environment(\.jsonUIPressOpacity) private var opacity
    @Environment(\.jsonUIPressAnimation) private var animation
    let base: Color?
    let pressed: Color?

    public init(base: Color?, pressed: Color? = nil) {
        self.base = base
        self.pressed = pressed
    }

    public func body(content: Content) -> some View {
        // The closure form does not reach into the safe area, where
        // `.background(color)` (a ShapeStyle) does by default: ignoresSafeArea
        // keeps a View on a screen edge painted there as today's View is.
        content.background {
            ((isPressed ? (pressed ?? base) : base).map { $0.opacity(opacity) } ?? Color.clear)
                .animation(animation, value: isPressed)
                .ignoresSafeArea()
        }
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

    @Environment(\.jsonUIPressAnimation) private var animation

    public var body: some View {
        Rectangle().fill(((isPressed ? (pressed ?? base) : base) ?? Color.clear).opacity(opacity))
            .animation(animation, value: isPressed)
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
    /// userInteractionEnabled gate shut) keeps the node still and lets no touch
    /// land on it (`allowsHitTesting`), so a tap goes to the views around it
    /// as a shut tap's does today; the Button stays enabled, so the parts
    /// inside keep their isEnabled and the node its @State (the 2026-12-24
    /// measurement: `.disabled` greyed the parts, a Button that comes and goes
    /// lost the @State). The action is not called while the gate is shut.
    ///
    /// `onLongPress`: the node's own long press, beside the Button (a long
    /// press inside the Button's label would never win against it); the tap
    /// that ends a press a long press was recognised in is not the action.
    public func pressAnimatedTap(animate: Bool? = nil, animation: ButtonPressAnimation? = nil, enabled: Bool = true,
                                 accessibility: ViewPressAccessibility = .combine,
                                 onLongPress: (() -> Void)? = nil,
                                 action: @escaping () -> Void) -> some View {
        PressAnimatedTap(content: self, animate: animate, animation: animation, enabled: enabled,
                         accessibility: accessibility, onLongPress: onLongPress, action: action)
    }
}

private struct PressAnimatedTap<Content: View>: View {
    @Environment(\.isEnabled) private var outerEnabled
    let content: Content
    let animate: Bool?
    let animation: ButtonPressAnimation?
    let enabled: Bool
    let accessibility: ViewPressAccessibility
    let onLongPress: (() -> Void)?
    let action: () -> Void
    /// A long press was recognised in the press that is going on.
    @State private var longPressed = false

    var body: some View {
        let press = ButtonPress.resolve(animate: animate, animation: animation, canBeTapped: enabled,
                                        defaults: SwiftJsonUIConfiguration.shared.view)
        Button(action: {
            if longPressed { longPressed = false; return }
            guard enabled else { return }
            // What the action changes is drawn as after today's onTapGesture: a
            // Button's action ran in a transaction that faded a text change over
            // ~0.3 s (the 2026-12-24 measurement). Only that animation is taken
            // away — the app's own withAnimation and .animation(_:value:) inside
            // still animate (disablesAnimations would stop them too).
            withTransaction(Transaction(animation: nil)) { action() }
        }) {
            content.contentShape(Rectangle()).environment(\.isEnabled, outerEnabled)
        }
        // the mark ends with the press it was set in: a long press released outside
        // (no action) does not take the next tap, one VoiceOver or a quick tap in a
        // scroll view makes without a pressed phase
        .buttonStyle(ViewPressStyle(press: press, pressBegan: { longPressed = false }, pressEnded: { longPressed = false }))
        .allowsHitTesting(enabled)
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in
            longPressed = true
            onLongPress?()
        }, including: onLongPress == nil ? .subviews : .all)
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
