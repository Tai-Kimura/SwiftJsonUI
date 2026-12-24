//
//  DynamicViewContainer.swift
//  SwiftJsonUI
//
//  Dynamic mode equivalent of view_converter.rb
//  Creates HStack/VStack/ZStack/WeightedStack matching tool-generated code exactly.
//
//  Modifier order (matches view_converter.rb):
//    1. Container content (HStack/VStack/ZStack/WeightedStack/EmptyView/Color.clear/Rectangle)
//    2. .coordinateSpace (if relative positioning in ZStack)
//    3. applyStandardModifiers (skip_padding if relative positioning)
//    4. gradient (if gradient set)
//    5. safe area insets (if SafeAreaView)
//

import SwiftUI
#if DEBUG


// MARK: - View Container
public struct DynamicViewContainer: View {
    let component: DynamicComponent
    let data: [String: Any]
    let viewId: String?

    public init(component: DynamicComponent, data: [String: Any], viewId: String? = nil) {
        self.component = component
        self.data = data
        self.viewId = viewId
    }

    public var body: some View {
        buildBody()
    }

    /// Data with weighted child flags stripped (for building children only)
    private var childData: [String: Any] {
        var d = data
        d.removeValue(forKey: "__isWeightedChild")
        d.removeValue(forKey: "__weightedParentOrientation")
        // Margin-ownership flags address THIS view's margin pass (its parent
        // container took them as offset / slot position); the children get
        // their own flag only from the container that owns their margins —
        // zstackChildData re-adds it for direct ZStack children. Forwarding
        // an inherited flag suppressed grandchild margins nothing had taken.
        d.removeValue(forKey: "__zstackMarginChild")
        d.removeValue(forKey: "__zstackPadHorizontal")
        d.removeValue(forKey: "__zstackPadVertical")
        d.removeValue(forKey: "__relativeMarginChild")
        d.removeValue(forKey: "__distributionFillOrientation")
        return d
    }

    /// `distribution: fill` — canon (`attribute_semantics.json`
    /// semantics.distribution.perValueMapping.fill.swiftui) is
    /// ".frame(maxWidth/maxHeight: .infinity) on each child": the SIZE half of
    /// distribution is carried to the CHILDREN, not spelled as a container
    /// arrangement. ios emitted nothing at all for it, which the ruling
    /// records as "`fill` stays inert on ios […] and ios does not".
    ///
    /// Passed the way the weighted-stack main axis already is, so the fill
    /// lands INSIDE the child's own modifier chain (before its background)
    /// rather than as an outer wrapper the child floats in.
    /// `explicitChildSizeWins` is enforced at the read site: only an
    /// undeclared axis fills.
    private func distributionFillData(_ orientation: String) -> [String: Any] {
        guard DeclaredSpelling.lowered(component.distribution, in: ViewAttributes.Distribution.declaredSpellings) == "fill" else { return childData }
        var d = childData
        d["__distributionFillOrientation"] = orientation
        return d
    }

    private func buildBody() -> AnyView {
        let children = getChildren()
        let orientation = component.orientation
        let needsRelativePositioning = orientation == nil &&
            RelativePositionConverter.childrenNeedRelativePositioning(children)

        // --- 1. Build container content (use childData to avoid flag propagation) ---
        var result: AnyView

        // tapBackground is drawn in the background slot and pressed by the tap
        // (applyBackground / applyOnClick), as on every node with a tap. It
        // was a StateAwareContainer around the content — on any View with a
        // tapBackground, tap or none, and painting only the content's own
        // bounds, inside the padding and the frame.
        result = AnyView(
            containerContent(children: children, orientation: orientation, needsRelativePositioning: needsRelativePositioning)
        )

        // --- 2. applyStandardModifiers (use original data with weighted flags for self) ---
        // Empty view with background: emptyContent already painted it as
        // Rectangle().fill (the codegen leaf contract, no safe-area bleed) —
        // painting again via .background stacked a second opaque layer.
        // `gradient` beats `background` on the same face (canon:
        // attribute_semantics.json backgroundFill — "one fill per face, the
        // more specific declaration wins"). Both ios paths painted the
        // background FIRST and put the gradient behind it, so a View
        // declaring both drew no gradient at all: the standard chain's
        // `.background(colour)` sits in front of the `.background(gradient)`
        // added afterwards, and a childless View paints the colour as opaque
        // CONTENT. E named the pair as one defect on both render paths;
        // skipping the colour fill is what makes the gradient the fill.
        let paintsGradient = gradientColors(component) != nil
        let backgroundPaintedByContent = children.isEmpty
            && component.commonString(\.background) != nil
            && !paintsGradient
        // The same fill takes no padding: there is no content to inset, and
        // padding applied outside the Rectangle left it painting only the
        // inner box — a 100 x 40 empty View with padding 8 painted 84 x 24,
        // while the padding is the element (user ruling 2026-10-06; ticket
        // ios-an-empty-view-with-a-background-paints-only-inside-its-padding).
        // codegen (sjui view_converter) skips it in the same case.
        result = DynamicModifierHelper.applyStandardModifiers(
            result,
            component: component,
            data: data,
            skipPadding: needsRelativePositioning || backgroundPaintedByContent,
            skipBackground: backgroundPaintedByContent || paintsGradient
        )

        // --- 3. gradient ---
        //
        // `View.gradient` is DECLARED as an array of colours. This read only
        // ever accepted a dictionary, so the declared spelling
        // (`gradient: ["#FF0000", "#0000FF"]`) cast to nil and no gradient was
        // drawn at all — `View/gradient__static` and every
        // `gradientDirection__*` row measured inert on ios for that one reason.
        // The dictionary form is a wider legacy shape the tool also emits, so
        // both are read; the array is canonical and wins.
        result = applyGradient(result, component: component)

        return result
    }

    @ViewBuilder
    private func containerContent(
        children: [DynamicComponent],
        orientation: String?,
        needsRelativePositioning: Bool
    ) -> some View {
        if children.isEmpty {
            emptyContent()
        } else if needsRelativePositioning {
            RelativePositioningContainer(
                children: children,
                parentComponent: component,
                data: childData,
                viewId: viewId
            )
        } else {
            let hasWeights = children.contains { child in
                (DynamicHelpers.resolveWeight(from: child, data: data) ?? 0) > 0
                    || (child.number(CommonAttributes.self, \.widthWeight, data: data) ?? 0) > 0
                    || (child.number(CommonAttributes.self, \.heightWeight, data: data) ?? 0) > 0
            }

            // `fillEqually` is the SIZE half of distribution, and it means
            // equal frames regardless of content — equal weights. It was
            // being spelled as a between-children Spacer alongside
            // `equalSpacing`, which is the GAP half: both values produced one
            // separator and neither produced equal sizes. Routing it here
            // keeps one sizing implementation instead of two.
            let fillsEqually = DeclaredSpelling.lowered(component.distribution, in: ViewAttributes.Distribution.declaredSpellings) == "fillequally"
            if (hasWeights || fillsEqually) && (orientation == "horizontal" || orientation == "vertical") {
                WeightedStackContainer(
                    orientation: orientation!,
                    children: children,
                    component: component,
                    data: childData,
                    viewId: viewId,
                    implicitWeight: fillsEqually ? 1 : 0
                )
            } else if DeclaredSpelling.lowered(component.distribution, in: ViewAttributes.Distribution.declaredSpellings) == "fill"
                        && (orientation == "horizontal" || orientation == "vertical") {
                fillStackContent(children: children, horizontal: orientation == "horizontal")
            } else if orientation == "horizontal" {
                hStackContent(children: children)
            } else if orientation == "vertical" {
                vStackContent(children: children)
            } else {
                zStackContent(children: children)
            }
        }
    }

    // MARK: - Empty content (no children)

    @ViewBuilder
    private func emptyContent() -> some View {
        let hasExplicitSize = (component.declaredWidth != nil && component.declaredWidth != 0) ||
            (component.declaredHeight != nil && component.declaredHeight != 0)
        let hasWeight = (DynamicHelpers.resolveWeight(from: component, data: data) ?? 0) > 0 ||
            (component.number(CommonAttributes.self, \.widthWeight, data: data) ?? 0) > 0 ||
            (component.number(CommonAttributes.self, \.heightWeight, data: data) ?? 0) > 0

        // Rectangle().fill is the codegen leaf contract: opaque paint that
        // does NOT bleed into the safe area (unlike .background, whose
        // default extends the colour under the status bar when the view
        // touches a safe-area edge — a declared 40pt child measured 102pt
        // tall through the status bar). The standard chain's applyBackground
        // is skipped for this case (buildBody passes skipBackground) so the
        // colour is painted exactly once — the double opaque layer used to
        // cast the declared .shadow twice.
        if component.commonString(\.background) != nil, gradientColors(component) == nil {
            // With data: a bound background ("@{x}") is the fill too. Read
            // without it, the binding resolved to nothing and an empty View
            // painted clear, while one with a child (the standard chain's
            // applyBackground) and codegen's Rectangle().fill painted it
            // (ticket 2026-11-08-ios-dynamic-empty-view-bound-background).
            let base = DynamicHelpers.getColor(component.commonString(\.background), data: data)
            if DynamicEventHelper.pressMoves(component, data: data) {
                PressFill(base: base, pressed: DynamicEventHelper.pressedBackgroundColor(component, data: data))
            } else if let pressed = DynamicEventHelper.pressedBackgroundColor(component, data: data) {
                PressedFill(pressed: pressed, base: base)
            } else {
                Rectangle()
                    .fill(base ?? Color.clear)
            }
        } else if hasExplicitSize || hasWeight || gradientColors(component) != nil {
            Color.clear
        } else if hasMargin {
            // A box of 0 that its margin can pad. EmptyView lays out nothing
            // in a stack, so the margin's `.padding` went with it and the
            // next child sat where the margin should have pushed it: 12pt
            // too high for a topMargin 12 (ticket ios-an-empty-views-margin-
            // vanishes-with-it). The margin is outer space and stays (user
            // ruling 2026-10-07; Android and web). Sized here, not by the
            // chain: an unsized Color.clear takes all the space offered.
            Color.clear.frame(width: 0, height: 0)
        } else {
            EmptyView()
        }
    }

    /// Whether this empty View declares a margin that resolves to non-zero
    /// (applyMargins pads by the same values).
    private var hasMargin: Bool {
        let m = DynamicHelpers.getMargins(from: component, data: data)
        return m.top != 0 || m.leading != 0 || m.bottom != 0 || m.trailing != 0
    }

    // MARK: - distribution: fill

    /// `distribution: fill` grows each child from its content
    /// (DistributionFillLayout). An HStack / VStack of `.frame(maxWidth:
    /// .infinity)` children split the axis equally whatever their content,
    /// which is fillEqually. A child declaring a size on the axis is fixed and
    /// keeps it; the layout reads that from the child.
    @ViewBuilder
    private func fillStackContent(children: [DynamicComponent], horizontal: Bool) -> some View {
        let spacingValue = component.number(ViewAttributes.self, \.spacing, data: data) ?? 0
        let orientation = horizontal ? "horizontal" : "vertical"
        let crossBias: CGFloat = horizontal
            ? Self.bias(getVerticalAlignmentFromGravity())
            : Self.bias(getHorizontalAlignmentFromGravity())
        DistributionFillLayout(axis: horizontal ? .horizontal : .vertical, spacing: spacingValue, crossBias: crossBias) {
            ForEach(Array(children.enumerated()), id: \.offset) { _, child in
                DynamicComponentBuilder(
                    component: child,
                    data: distributionFillData(orientation),
                    viewId: viewId,
                    parentOrientation: orientation
                )
            }
        }
        .modifier(SafeAreaModifier(component: component))
    }

    private static func bias(_ alignment: VerticalAlignment) -> CGFloat {
        alignment == .bottom ? 1 : (alignment == .center ? 0.5 : 0)
    }

    private static func bias(_ alignment: HorizontalAlignment) -> CGFloat {
        alignment == .trailing ? 1 : (alignment == .center ? 0.5 : 0)
    }

    // MARK: - HStack

    @ViewBuilder
    private func hStackContent(children: [DynamicComponent]) -> some View {
        let spacingValue = component.number(ViewAttributes.self, \.spacing, data: data) ?? 0
        let distribution = DeclaredSpelling.lowered(component.distribution, in: ViewAttributes.Distribution.declaredSpellings)
        let gravity = component.gravity
        // Spacer gating follows view_converter.rb exactly, and it is NOT
        // uniform: the leading spacer (:217) and the between-children ones
        // (:367) have no size condition, while the TRAILING one (:383) keeps
        // `width_expands`. Removing all three was wrong — a trailing spacer
        // in a wrapContent container expands it and swallows the right
        // padding, which is how paddingRight/paddingEnd/rightPadding went
        // inert in the 3rd measurement round.
        //
        // The asymmetry is load-bearing because the gravity extractor
        // DEFAULTS to "left"/"top": an undeclared gravity reads as left, so
        // the trailing condition is true for every plain horizontal stack.
        // Only the size gate keeps that from firing everywhere.
        let widthExpands = component.widthRaw == "matchParent" || component.widthRaw == "-1" ||
            component.declaredWidth == .infinity || component.declaredWidth == -1

        // Gap semantics (E's construction table, canon in
        // attribute_semantics.json): spacer counts make the ratios, all
        // Spacer(minLength: 0).
        //   equalSpacing   = between-children only — first/last child flush
        //   equalCentering = 1 at each edge, 2 between — edge:gap = 1:2,
        //                    so child CENTERS are equally spaced
        // The two used to share one structure (edge 1 / between 1), which is
        // exactly the ios collapsedPair. A declared gap distribution owns the
        // free space, so the gravity packing spacers stand down for it.
        let distributesGaps = distribution == "equalspacing" || distribution == "equalcentering"
        // The trailing-edge spacer only stays out of a wrapContent axis
        // (where it would expand the container and swallow the trailing
        // padding — the measured round-3 bug). A FIXED width has free space
        // for the ratio and cannot be expanded, so the widthExpands gate is
        // too narrow for it.
        let widthIsWrapContent = component.declaredWidth == nil
        // A child that takes the free space with a Spacer of its own
        // (alignRight, centerHorizontal, ...) stands the gravity Spacer down
        // (DynamicComponentBuilder.takesMainAxisSpace).
        let childTakesSpace = children.contains {
            DynamicComponentBuilder.takesMainAxisSpace($0, orientation: "horizontal", data: distributionFillData("horizontal"))
        }

        HStack(alignment: getVerticalAlignmentFromGravity(), spacing: spacingValue) {
            // Leading edge spacer: equalCentering's half-gap, or right-gravity
            // packing — or a rightToLeft row with no horizontal gravity, which
            // starts at the right edge (DirectionStart).
            if distribution == "equalcentering" ||
                (!distributesGaps && !childTakesSpace && (extractHorizontalFromGravity(gravity) == "right" || DirectionStart.edge(of: component) == "right")) {
                Spacer(minLength: 0)
            }

            ForEach(Array(children.enumerated()), id: \.offset) { index, child in
                DynamicComponentBuilder(
                    component: child,
                    data: distributionFillData("horizontal"),
                    viewId: viewId,
                    parentOrientation: "horizontal"
                )

                // Distribution spacers between children
                if index < children.count - 1 {
                    // `fillequally` is no longer here: it is a SIZE value and
                    // routes to the weighted path above. Emitting a separator
                    // for it made it indistinguishable from `equalSpacing`.
                    if distribution == "equalspacing" {
                        Spacer(minLength: 0)
                    } else if distribution == "equalcentering" {
                        Spacer(minLength: 0)
                        Spacer(minLength: 0)
                    }
                }
            }

            // Trailing edge spacer: equalCentering's half-gap, or left-gravity packing
            if distribution == "equalcentering" {
                if !widthIsWrapContent {
                    Spacer(minLength: 0)
                }
            } else if widthExpands && !distributesGaps && !childTakesSpace &&
                extractHorizontalFromGravity(gravity) == "left" && DirectionStart.edge(of: component) == nil {
                Spacer(minLength: 0)
            }
        }
        .modifier(SafeAreaModifier(component: component))
    }

    // MARK: - VStack

    @ViewBuilder
    private func vStackContent(children: [DynamicComponent]) -> some View {
        let spacingValue = component.number(ViewAttributes.self, \.spacing, data: data) ?? 0
        let distribution = DeclaredSpelling.lowered(component.distribution, in: ViewAttributes.Distribution.declaredSpellings)
        let gravity = component.gravity
        // Same asymmetry as hStackContent: leading and between-children have
        // no size condition, the trailing one keeps it (view_converter.rb:385).
        let heightExpands = component.heightRaw == "matchParent" || component.heightRaw == "-1" ||
            component.declaredHeight == .infinity || component.declaredHeight == -1

        // Same gap construction as hStackContent — see the table there.
        let distributesGaps = distribution == "equalspacing" || distribution == "equalcentering"
        let heightIsWrapContent = component.declaredHeight == nil
        // As in hStackContent: a child's own Spacer stands the gravity one down.
        let childTakesSpace = children.contains {
            DynamicComponentBuilder.takesMainAxisSpace($0, orientation: "vertical", data: distributionFillData("vertical"))
        }

        VStack(alignment: getHorizontalAlignmentFromGravity(), spacing: spacingValue) {
            // Leading edge spacer: equalCentering's half-gap, or bottom-gravity
            // packing — or a bottomToTop column with no vertical gravity, which
            // starts at the bottom edge (DirectionStart).
            if distribution == "equalcentering" ||
                (!distributesGaps && !childTakesSpace && (extractVerticalFromGravity(gravity) == "bottom" || DirectionStart.edge(of: component) == "bottom")) {
                Spacer(minLength: 0)
            }

            ForEach(Array(children.enumerated()), id: \.offset) { index, child in
                DynamicComponentBuilder(
                    component: child,
                    data: distributionFillData("vertical"),
                    viewId: viewId,
                    parentOrientation: "vertical"
                )

                // Distribution spacers between children
                if index < children.count - 1 {
                    // `fillequally` is no longer here: it is a SIZE value and
                    // routes to the weighted path above. Emitting a separator
                    // for it made it indistinguishable from `equalSpacing`.
                    if distribution == "equalspacing" {
                        Spacer(minLength: 0)
                    } else if distribution == "equalcentering" {
                        Spacer(minLength: 0)
                        Spacer(minLength: 0)
                    }
                }
            }

            // Trailing edge spacer: equalCentering's half-gap, or top-gravity packing
            if distribution == "equalcentering" {
                if !heightIsWrapContent {
                    Spacer(minLength: 0)
                }
            } else if heightExpands && !distributesGaps && !childTakesSpace &&
                extractVerticalFromGravity(gravity) == "top" && DirectionStart.edge(of: component) == nil {
                Spacer(minLength: 0)
            }
        }
        .modifier(SafeAreaModifier(component: component))
    }

    // MARK: - ZStack

    @ViewBuilder
    private func zStackContent(children: [DynamicComponent]) -> some View {
        // Frame-context margins: individual left/right/top/bottomMargin on a
        // ZStack child are a full-margin OFFSET (the codegen contract —
        // apply_zstack_positioning), not padding. Padding around the child
        // half-shifts inside a center-aligned frame (measured d up to 143 on
        // the common margin fixtures); the offset moves the child by exactly
        // the declared margin in every context. The child's own padding pass
        // is suppressed via __zstackMarginChild; center* declarations reset
        // the matching axis, same as the codegen helper.
        ZStack(alignment: component.alignment ?? .topLeading) {
            ForEach(Array(children.enumerated()), id: \.offset) { _, child in
                DynamicComponentBuilder(
                    component: child,
                    data: zstackChildData,
                    viewId: viewId
                )
                .offset(zstackMarginOffset(for: child))
            }
        }
        .modifier(SafeAreaModifier(component: component))
    }

    private var zstackChildData: [String: Any] {
        var d = childData
        d["__zstackMarginChild"] = true
        let (padH, padV) = zstackPadsAxes
        d["__zstackPadHorizontal"] = padH
        d["__zstackPadVertical"] = padV
        return d
    }

    /// The axes on which a ZStack child pads its individual margins in full
    /// rather than taking them as an offset: those the ZStack aligns to an
    /// edge (leading / trailing, top / bottom).
    ///
    /// There the margin is the gap to that edge and part of the child's
    /// size, as on Android and web: a child at the top-left with a right
    /// or bottom margin stays at its own left / top margin, and a
    /// wrapContent ZStack holds the margins. The offset (left − right,
    /// top − bottom) moved such a child out by the far margin and left the
    /// margins out of the ZStack's size (ticket
    /// sjui-overlay-child-far-margin-moves-it-out, family table
    /// 2026-11-10). An axis the ZStack centres keeps the offset, which is
    /// what a centred frame needs to move the child by the full margin.
    private var zstackPadsAxes: (Bool, Bool) {
        let alignment = component.alignment ?? .topLeading
        return (alignment.horizontal != .center, alignment.vertical != .center)
    }

    private func zstackMarginOffset(for child: DynamicComponent) -> CGSize {
        guard child.margins == nil else { return .zero }
        let left = child.margin(.leftMargin, data: childData)
        let right = child.margin(.rightMargin, data: childData)
        let top = child.margin(.topMargin, data: childData)
        let bottom = child.margin(.bottomMargin, data: childData)
        var x = left - right
        var y = top - bottom
        let common = child.typedAttributes(CommonAttributes.self)
        func centres(_ attr: AttrValue<Bool>?) -> Bool {
            DynamicHelpers.resolveBool(attr, legacy: nil, data: childData) == true
        }
        if centres(common.centerInParent) {
            return .zero
        }
        if centres(common.centerHorizontal) { x = 0 }
        if centres(common.centerVertical) { y = 0 }
        // An edge-aligned axis pads the margins in full instead
        // (zstackPadsAxes, offsetOwnedMarginInsets).
        let (padH, padV) = zstackPadsAxes
        if padH { x = 0 }
        if padV { y = 0 }
        return CGSize(width: x, height: y)
    }

    // MARK: - Gradient

    /// The gradient's colours, or nil when this view has no drawable gradient.
    ///
    /// One function so the fill-precedence decision below and the paint here
    /// cannot disagree: the background is skipped in exactly the cases a
    /// gradient is actually drawn. The machinery itself is shared with
    /// every container that declares `gradient` (DynamicGradientPainter).
    private func gradientColors(_ component: DynamicComponent) -> [Color]? {
        DynamicGradientPainter.gradientColors(
            component,
            colorsRaw: component.typedAttributes(ViewAttributes.self).gradient
        )
    }

    private func applyGradient(_ view: AnyView, component: DynamicComponent) -> AnyView {
        DynamicGradientPainter.apply(
            view,
            component: component,
            colorsRaw: component.typedAttributes(ViewAttributes.self).gradient,
            direction: component.enumString(ViewAttributes.self, \.gradientDirection)
        )
    }

    // MARK: - Helpers

    private func getChildren() -> [DynamicComponent] {
        guard let child = component.childComponents else { return [] }
        let direction = DeclaredSpelling.lowered(component.direction, in: ViewAttributes.Direction.declaredSpellings)
        let filtered = child.filter { $0.isValid || $0.include != nil }
        if direction == "bottomtotop" || direction == "righttoleft" {
            return filtered.reversed()
        }
        return filtered
    }

    /// Extract horizontal gravity component (matches Ruby extract_horizontal_from_gravity)
    private func extractHorizontalFromGravity(_ gravity: [String]?) -> String {
        GravityAxes.horizontal(gravity)
    }

    /// Extract vertical gravity component (matches Ruby extract_vertical_from_gravity)
    private func extractVerticalFromGravity(_ gravity: [String]?) -> String {
        GravityAxes.vertical(gravity)
    }

    private func getVerticalAlignmentFromGravity() -> VerticalAlignment {
        let v = extractVerticalFromGravity(component.gravity)
        switch v {
        case "bottom": return .bottom
        case "center": return .center
        default: return .top
        }
    }

    private func getHorizontalAlignmentFromGravity() -> HorizontalAlignment {
        let h = extractHorizontalFromGravity(component.gravity)
        switch h {
        case "right": return .trailing
        case "center": return .center
        default: return .leading
        }
    }
}
// MARK: - Force re-evaluation when data dictionary changes
extension DynamicViewContainer: Equatable {
    public static func == (lhs: DynamicViewContainer, rhs: DynamicViewContainer) -> Bool { false }
}
#endif // DEBUG
