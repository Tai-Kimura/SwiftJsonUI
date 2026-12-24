//
//  ButtonConverter.swift
//  SwiftJsonUI
//
//  Dynamic mode equivalent of button_converter.rb
//  Creates StateAwareButtonView matching tool-generated code exactly.
//
//  Modifier order (matches button_converter.rb):
//    1. StateAwareButtonView(...) with internal: text, action, font, colors,
//       cornerRadius, border, padding, enabled, width, height
//    2. apply_frame_constraints
//    3. apply_frame_size
//    4. apply_margins
//    5. accessibilityIdentifier
//

import SwiftUI
#if DEBUG

public struct ButtonConverter {

    /// Convert DynamicComponent to SwiftUI StateAwareButtonView
    /// Matches button_converter.rb convert_state_aware_button method exactly
    public static func convert(
        component: DynamicComponent,
        data: [String: Any],
        parentOrientation: String? = nil
    ) -> AnyView {
        let attrs = component.typedAttributes(ButtonAttributes.self)
        // --- 1. Build StateAwareButtonView ---

        // Icon (`image`) — a bare name is an asset name, a binding resolves
        // through data (same resolution as Image#srcName).
        // rawRepresentation gives back the layout spelling — the static name
        // or "@{expr}" — which processText then interpolates against data.
        let image = DynamicHelpers.processText(
            attrs.image?.rawRepresentation as? String, data: data
        )
        let hasImage = !image.isEmpty

        // Text with binding support. "Button" is the placeholder for a button
        // with nothing in it, so it does not apply once there is an icon —
        // otherwise an icon-only button renders the word "Button" beside it
        // (button_converter.rb makes the same call).
        //
        // processText returns "" for a missing text, never nil, so the old
        // `?? "Button"` never fired and a text-less button rendered blank
        // here while the generated code rendered "Button". Checking the
        // empty string restores that parity.
        let rawText = DynamicHelpers.processText(
            component.string(ButtonAttributes.self, \.text), data: data
        )
        let processedText = (rawText.isEmpty && !hasImage) ? "Button" : rawText
        let text = processedText.dynamicLocalized()

        // Build partialAttributes (same as label)
        let partialAttributes = buildPartialAttributes(component: component, data: data)

        // Action - onClick uses binding format @{functionName}; legacy
        // "onclick" selector format resolves to the same data-dict closure.
        // `canTap` gates the handler's call, as it gates every other type's
        // tap (DynamicEventHelper.tapGateOpen) — not `.disabled`: a button
        // that cannot be tapped is not disabled to VoiceOver.
        let tapOpen = DynamicEventHelper.tapGateOpen(component, data: data)
        let action: () -> Void = {
            guard tapOpen else { return }
            for handler in component.effectiveOnClickHandlers {
                DynamicEventHelper.callWithId(handler, id: LayoutPath.viewId(of: component), data: data)
            }
        }

        // Font properties
        // `font` doubles as a weight spelling ("bold" etc.) — the codegen
        // path resolves it through apply_font_modifiers; the explicit
        // fontWeight wins when both are declared.
        // Button declares fontSize as `number` only — the generated table
        // carries a plain `Double?`, so there is no binding form to resolve.
        let fontSize = attrs.fontSize.map { CGFloat($0) }
        // `fontWeight` is string|number|binding. The hand-decoded String?
        // hands "@{expr}" straight to the weight vocabulary, which matches
        // nothing — the same union the codegen halves read differently (49-B).
        let resolvedFontWeight: String? = {
            guard let raw = attrs.fontWeight?.rawRepresentation else { return component.fontWeightSpelling() }
            if let s = raw as? String { return DynamicHelpers.processText(s, data: data) }
            return String(describing: raw)
        }()
        let fontWeight = resolvedFontWeight ?? {
            if let f = component.typedAttributes(ButtonAttributes.self).font,
               ["bold", "semibold", "medium", "light", "thin", "ultralight", "heavy", "black"].contains(f.lowercased()) {
                return f
            }
            return nil
        }()

        // fontFamily with binding support — same resolution as
        // LabelConverter. StateAwareButtonView hands it to
        // PartialAttributedText, whose FontSpec path routes family + weight +
        // size through SwiftJsonUIConfiguration.fontProvider (the declared
        // Button.fontFamily semantics).
        let fontFamily: String? = {
            if let expr = attrs.fontFamily?.bindingExpression {
                // Canonical string value context (Binding<String> unwraps)
                if let family = DynamicBindingResolver.resolveString(expression: expr, data: data) {
                    return family
                }
                return nil
            }
            return attrs.fontFamily?.rawRepresentation as? String
        }()

        // Color properties
        let fontColor = DynamicHelpers.getColor(
            component.string(ButtonAttributes.self, \.fontColor), data: data
        )
        let backgroundColor = DynamicHelpers.getColor(component.commonString(\.background), data: data)
        // `highlightBackground` is the UIKit-era spelling of the pressed-state
        // background; `tapBackground` wins when both are declared. Same rule
        // as button_converter.rb:188-194 and rjui button_converter.rb:68.
        let buttonAttrs = component.typedAttributes(ButtonAttributes.self)
        let tapBackground = DynamicHelpers.getColor(
            buttonAttrs.tapBackground ?? buttonAttrs.highlightBackground, data: data
        )
        // Read through the generated extraction so the `hilightColor` typo
        // alias resolves — 49-E folded that second declaration into an alias,
        // and the hand-decoded property never saw it.
        let highlightColor = DynamicHelpers.getColor(
            buttonAttrs.highlightColor?.rawRepresentation as? String,
            data: data
        )
        let disabledFontColor = DynamicHelpers.getColor(
            component.string(ButtonAttributes.self, \.disabledFontColor), data: data
        )
        let disabledBackground = DynamicHelpers.getColor(
            component.typedAttributes(CommonAttributes.self).disabledBackground?.rawRepresentation as? String,
            data: data
        )

        // Icon tint: only when the layout asked for one — a template
        // rendering mode would flatten a multi-colour asset to a single
        // colour. Same rule as the Compose and web converters.
        let imageTint = hasImage
            ? DynamicHelpers.getColor(component.commonString(\.tintColor), data: data)
                ?? DynamicHelpers.getColor(
                    component.string(ButtonAttributes.self, \.fontColor), data: data
                )
            : nil

        // Corner radius, border - all applied inside StateAwareButtonView
        let cornerRadius = component.number(CommonAttributes.self, \.cornerRadius, data: data)
        let borderWidth = component.number(CommonAttributes.self, \.borderWidth, data: data)
        let borderColor = DynamicHelpers.getColor(component.commonString(\.borderColor), data: data)

        // Padding
        let padding = DynamicHelpers.getPadding(from: component, data: data)

        // Enabled state (with binding support)
        let isEnabled = DynamicHelpers.resolveBool(
            component.typedAttributes(CommonAttributes.self).enabled, legacy: nil, data: data
        ) ?? true

        // Handle width/height - pass to StateAwareButtonView so background fills the frame
        var buttonWidth = component.declaredWidth
        var buttonHeight = component.declaredHeight

        // matchParent handling
        if component.widthRaw == "matchParent" || component.declaredWidth == -1 {
            buttonWidth = -1
        }
        if component.heightRaw == "matchParent" || component.declaredHeight == -1 {
            buttonHeight = -1
        }

        // weight handling (number|binding — resolve `@{binding}` from data)
        if let weight = DynamicHelpers.resolveWeight(from: component, data: data), weight > 0 {
            let effectiveOrientation = parentOrientation
                ?? component.rawAttribute("parent_orientation") as? String
            if effectiveOrientation == "horizontal" {
                buttonWidth = -1
            } else if effectiveOrientation == "vertical" {
                buttonHeight = -1
            }
        }

        let press = pressInputs(component, data: data)
        var result = AnyView(
            StateAwareButtonView(
                text: text,
                partialAttributes: partialAttributes,
                action: action,
                fontSize: fontSize,
                fontWeight: fontWeight != nil ? DynamicHelpers.fontWeightFromString(fontWeight) : nil,
                fontFamily: fontFamily,
                fontColor: fontColor,
                backgroundColor: backgroundColor,
                tapBackground: tapBackground,
                highlightColor: highlightColor,
                disabledFontColor: disabledFontColor,
                disabledBackground: disabledBackground,
                cornerRadius: cornerRadius,
                borderWidth: borderWidth,
                borderColor: borderColor,
                padding: padding,
                isEnabled: isEnabled,
                width: buttonWidth,
                height: buttonHeight,
                image: hasImage ? image : nil,
                imageTint: imageTint,
                textAlignment: buttonTextAlignment(component),
                pressAnimate: press.animate,
                pressAnimation: press.animation,
                pressEnabled: press.enabled
            )
        )

        // --- 2. apply_frame_constraints ---
        result = DynamicModifierHelper.applyFrameConstraints(result, component: component, data: data)

        // --- 3. apply_frame_size ---
        result = DynamicModifierHelper.applyFrameSize(result, component: component, data: data)

        // shadow and opacity, where codegen draws them (button_converter.rb
        // apply_common_decorations, after the frame and before the margins).
        // This chain does not run applyStandardModifiers, so neither drew here:
        // a declared opacity left the Button opaque (ticket
        // 2026-11-07-declared-binding-slots-and-dynamic-shadow).
        result = DynamicModifierHelper.applyShadow(result, component: component, data: data)
        result = DynamicModifierHelper.applyOpacity(result, component: component, data: data)

        // --- 4. apply_margins ---
        // The frames gate's measuring element, inside the margins (applyConformanceFrame).
        result = DynamicModifierHelper.applyConformanceFrame(result, component: component)
        // The tap, inside the offset and the margins (standardOrder: events and
        // hitTesting after conformanceFrame): its receiver is the id box, margin
        // out (jsonui-cli ticket sjui-a-combined-taps-id-box-takes-its-margin-in).
        // --- 4.7. onLongPress (common attribute) ---
        // Button runs its own modifier bag (no applyStandardModifiers), so the
        // shared onLongPress gesture is applied here; simultaneousGesture keeps
        // the Button's own tap action working.
        result = DynamicEventHelper.applyOnLongPress(result, component: component, data: data)

        // userInteractionEnabled, outside the button's
        // own tap and long press (the standard chain's hitTesting stage, which
        // this hand-built chain did not run)
        result = DynamicModifierHelper.applyHitTesting(result, component: component, data: data)

        // The offset, at the standard order's place (standardOrder: conformance
        // frame, offset, margins). This chain does not run
        // applyStandardModifiers, and until 10.29.7 it had no offset stage, so
        // offsetX / offsetY moved nothing here while codegen and Android moved
        // the view (ticket sjui-dynamic-offsetx-is-not-applied-to-label-button-
        // and-textview).
        result = DynamicModifierHelper.applyOffset(result, component: component, data: data)
        result = DynamicModifierHelper.applyMargins(result, component: component, data: data)

        // --- 4.5. buttonStyle (common attribute; plain/bordered/borderedProminent/borderless) ---
        if let style = attrs.common.style {
            switch style {
            case "plain": result = AnyView(result.buttonStyle(.plain))
            case "bordered": result = AnyView(result.buttonStyle(.bordered))
            case "borderedProminent": result = AnyView(result.buttonStyle(.borderedProminent))
            case "borderless": result = AnyView(result.buttonStyle(.borderless))
            case "automatic": result = AnyView(result.buttonStyle(.automatic))
            default: break
            }
        }

        // --- 4.6. confirmationDialog / alert (iOS 15+, common attributes) ---
        // Mirrored from DynamicModifierHelper.applyStandardModifiers so that
        // Button — which runs its own modifier bag without applyStandardModifiers —
        // still honors the shared `confirmationDialog` / `alert` attributes.
        if #available(iOS 15.0, *) {
            result = DynamicModifierHelper.applyConfirmationDialog(result, component: component, data: data)
            result = DynamicModifierHelper.applyAlert(result, component: component, data: data)
        }

        // tintColor — the accent of the operable parts (a link's colour, the
        // cursor, a control's accent), never the text colour (jsonui-cli
        // 1.9.0). This chain does not run applyStandardModifiers, where the
        // tint stage lives, so it was never drawn here.
        result = DynamicModifierHelper.applyTint(result, component: component, data: data)

        // --- 5. accessibilityIdentifier ---
        result = DynamicModifierHelper.applyAccessibilityId(result, component: component)

        // Last, as the standard chain's controlAccessibility stage (sjui's after_bag): accessibilityLabel and
        // accessibilitySelected. This hand-built chain never ran that stage, so neither reached VoiceOver here.
        result = ControlAccessibility.apply(result, component: component, data: data)

        return result
    }

    // MARK: - PartialAttributes builder (same as LabelConverter)

    private static func buildPartialAttributes(
        component: DynamicComponent,
        data: [String: Any]
    ) -> [PartialAttribute]? {
        guard let rawAttrs = component.partialAttributes,
              let attrsArray = rawAttrs.value as? [[String: Any]], !attrsArray.isEmpty else {
            return nil
        }
        return attrsArray.compactMap { dict -> PartialAttribute? in
            // Resolve onClick closure from data dictionary
            var onClickClosure: (() -> Void)? = nil
            // Both spellings, the canonical onClick first (LabelConverter.partialHandlerName).
            if let propName = LabelConverter.partialHandlerName(dict) {
                onClickClosure = data[propName] as? () -> Void
            }

            // Parse fontSize from CGFloat or Int
            var fontSize: CGFloat? = nil
            if let fs = DynamicDecodingHelper.number(dict["fontSize"]) {
                fontSize = fs
            }

            // Parse fontWeight
            var fontWeight: Font.Weight? = nil
            if let fw = dict["fontWeight"] as? String {
                fontWeight = Font.Weight.from(string: fw)
            }

            // Use range-based or textPattern-based init
            if let rangeArray = dict["range"] as? [Int], rangeArray.count == 2, rangeArray[0] < rangeArray[1] {
                return PartialAttribute(
                    range: rangeArray[0]..<rangeArray[1],
                    fontColor: (dict["fontColor"] as? String).flatMap { DynamicHelpers.getColor($0) },
                    fontSize: fontSize,
                    fontWeight: fontWeight,
                    underline: dict["underline"] as? Bool ?? false,
                    strikethrough: dict["strikethrough"] as? Bool ?? false,
                    backgroundColor: (dict["background"] as? String).flatMap { DynamicHelpers.getColor($0) },
                    onClick: onClickClosure,
                    onClickActionName: dict["onClick"] as? String ?? dict["onclick"] as? String
                )
            } else if let pattern = dict["range"] as? String {
                return PartialAttribute(
                    textPattern: pattern,
                    fontColor: (dict["fontColor"] as? String).flatMap { DynamicHelpers.getColor($0) },
                    fontSize: fontSize,
                    fontWeight: fontWeight,
                    underline: dict["underline"] as? Bool ?? false,
                    strikethrough: dict["strikethrough"] as? Bool ?? false,
                    backgroundColor: (dict["background"] as? String).flatMap { DynamicHelpers.getColor($0) },
                    onClick: onClickClosure,
                    onClickActionName: dict["onClick"] as? String ?? dict["onclick"] as? String
                )
            } else {
                return nil
            }
        }
    }
}

extension ButtonConverter {
    /// The press animation as written (nil: the app's button default), and
    /// whether the Button can be tapped: one that writes either does not move
    /// while canTap or userInteractionEnabled is false, as codegen passes it.
    static func pressInputs(_ component: DynamicComponent, data: [String: Any])
        -> (animate: Bool?, animation: ButtonPressAnimation?, enabled: Bool) {
        let attrs = component.typedAttributes(ButtonAttributes.self)
        return (attrs.animate,
                ButtonPressAnimation.from(json: attrs.animation),
                DynamicEventHelper.tapGateOpen(component, data: data)
                    && !DynamicModifierHelper.stopsHitTesting(component, data: data))
    }

    /// Where a Button's text sits across it: `textAlign` (Left / Center /
    /// Right), default the centre — the SSoT places a Button's text
    /// horizontally by textAlign alone (ruling 2026-09-27). Until
    /// SwiftJsonUI 10.29.0 the Dynamic renderer did not read it, and the text
    /// stood in the middle whatever it said.
    ///
    /// Read on BUTTON's declaration, case and all (jsonui-cli 822e5efe, as
    /// sjui's button_text_alignment and kjui read it): Button declares
    /// Left / Center / Right only, so `left`, `LEFT`, `start`, `leading`,
    /// `end`, `trailing` are undeclared and draw the default, the centre.
    /// Not through `textAlignSpelling()`, which reads LabelAttributes first —
    /// Label declares the lower case too, so a Button's `left` parsed as
    /// declared by Label's declaration. Ticket
    /// sjui-button-textalign-read-case-insensitively.
    static func buttonTextAlignment(_ component: DynamicComponent) -> HorizontalAlignment {
        switch component.typedAttributes(ButtonAttributes.self).textAlign {
        case .known(.left)?: return .leading
        case .known(.right)?: return .trailing
        default: return .center
        }
    }
}

#endif // DEBUG
