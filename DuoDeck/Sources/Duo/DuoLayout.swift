//
//  DuoLayout.swift
//  DuoDeck
//
//  The single place in the app that touches the iPhone Duo layout APIs.
//
//  Two rules drive everything in this file, both straight from
//  "Strike a pose with adaptive layouts on iPhone Duo" (Tech Talk 111463):
//
//    1. Layout decisions come from the *reserved regions* and from
//       ArrangementView — never from the hinge angle. The system knows which
//       physical portions of the panel are usable; we do not.
//    2. The hinge angle is for interactions and effects only. That lives in
//       FoldEffects.swift, deliberately in a different file so the two never
//       get mixed up.
//
//  Everything that needs the iOS 27.1 SDK is behind DUODECK_DUO_SDK so the
//  target still compiles on an older toolchain, and behind `#available` so it
//  still runs on every non-folding iPhone.
//

import SwiftUI

// MARK: - Division awareness

/// Describes whether the display is currently split by a physical division
/// (the fold), and where that division sits.
///
/// Derived from `reservedRegions(kind: .division)` — the supported way to ask
/// "is this panel currently two working surfaces?".
struct DivisionInfo: Equatable {
    /// True when a division region is currently active, i.e. the panel is
    /// physically creased in a way that splits the usable area.
    var hasActiveDivision: Bool = false

    /// The division's rect in the coordinate space of the reading view.
    var frame: CGRect = .zero

    /// Insets the system asks us to keep clear on either side of the division.
    var margins: EdgeInsets = EdgeInsets()

    /// A layout with no division: every non-folding iPhone, plus a Duo that is
    /// closed or laid fully flat.
    static let none = DivisionInfo()
}

private struct DivisionInfoKey: EnvironmentKey {
    static let defaultValue = DivisionInfo.none
}

extension EnvironmentValues {
    /// The current division state, published by `ReadsDivision`.
    var divisionInfo: DivisionInfo {
        get { self[DivisionInfoKey.self] }
        set { self[DivisionInfoKey.self] = newValue }
    }
}

/// Reads the active division region and publishes it into the environment.
///
/// Wrap this around a subtree once, high up. Views below read
/// `@Environment(\.divisionInfo)` rather than each running their own
/// GeometryReader.
struct ReadsDivision<Content: View>: View {
    @ViewBuilder var content: Content

    @State private var info: DivisionInfo = .none

    var body: some View {
        // Deliberately NOT a GeometryReader. A GeometryReader fills all
        // offered space and top-leading aligns its children, so wrapping the
        // app's content in one to read a value would quietly change the
        // layout it is measuring. `onGeometryChange` hands us the same proxy
        // without touching sizing.
        content
            .environment(\.divisionInfo, info)
            .onGeometryChange(for: DivisionInfo.self) { proxy in
                Self.divisionInfo(from: proxy)
            } action: { newValue in
                info = newValue
            }
    }

    private static func divisionInfo(from proxy: GeometryProxy) -> DivisionInfo {
        #if DUODECK_DUO_SDK
        if #available(iOS 27.1, *) {
            // `.division` is the fold. `.occlusion` (the cameras) is a
            // different question and is handled by avoidsOcclusions().
            let regions = proxy.reservedRegions(kind: .division)
            guard let region = regions.first(where: { $0.isActive }) else {
                return .none
            }
            return DivisionInfo(
                hasActiveDivision: true,
                frame: region.frame,
                margins: region.margins
            )
        }
        #endif
        return .none
    }
}

// MARK: - The arrangement

/// DuoDeck's primary/secondary container.
///
/// On a Duo with an active division this resolves to the system
/// `ArrangementView`, so the game screen and the controller land on opposite
/// sides of the fold without us doing any arithmetic. Everywhere else it
/// degrades to a plain stack, which is exactly what a normal iPhone wants.
///
/// Per Apple's guidance this is placed *below* the navigation container, never
/// inside a `List` or `ScrollView`, and never wrapped around a
/// `NavigationSplitView`.
struct DuoArrangement<Primary: View, Secondary: View>: View {
    /// How much of the available space the primary view should try to take
    /// when there is no division to snap to. Ignored once a division is active
    /// — the fold wins.
    var primaryRatio: Double = 0.5

    @ViewBuilder var primary: Primary
    @ViewBuilder var secondary: Secondary

    var body: some View {
        #if DUODECK_DUO_SDK
        if #available(iOS 27.1, *) {
            ArrangementView {
                primary
                    .splitArrangementLayoutRatio(primaryRatio)
            } secondary: {
                secondary
            }
            // `.split` keeps both halves visible and lets the system place
            // them around the division. We allow both axes so the same screen
            // works folded (stacked around the crease) and unfolded in
            // landscape (side by side).
            .arrangementViewStyle(.split.axes([.horizontal, .vertical]))
        } else {
            fallback
        }
        #else
        fallback
        #endif
    }

    /// Non-Duo layout: content above, controls below, sized by ratio.
    ///
    /// This is not a second-class path — it is what the app looks like on
    /// every iPhone shipping today, so it gets the same care.
    private var fallback: some View {
        GeometryReader { proxy in
            let isWide = proxy.size.width > proxy.size.height
            if isWide {
                HStack(spacing: 0) {
                    primary.frame(width: proxy.size.width * primaryRatio)
                    secondary
                }
            } else {
                VStack(spacing: 0) {
                    primary.frame(height: proxy.size.height * primaryRatio)
                    secondary
                }
            }
        }
    }
}

// MARK: - Occlusions

extension View {
    /// Keeps content clear of occlusion regions — on Duo, the two front
    /// cameras punched into the inner panel.
    ///
    /// Applied to the game display so a framebuffer never has a camera sitting
    /// in the middle of it.
    func avoidsOcclusions() -> some View {
        modifier(OcclusionAvoidingModifier())
    }
}

private struct OcclusionAvoidingModifier: ViewModifier {
    @State private var topInset: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .padding(.top, topInset)
            .onGeometryChange(for: CGFloat.self) { proxy in
                Self.topOcclusionInset(from: proxy)
            } action: { newValue in
                topInset = newValue
            }
    }

    private static func topOcclusionInset(from proxy: GeometryProxy) -> CGFloat {
        #if DUODECK_DUO_SDK
        if #available(iOS 27.1, *) {
            let regions = proxy.reservedRegions(kind: .occlusion)
            // Only occlusions that intrude from the top edge push content down;
            // anything else is handled by the safe area already.
            return regions
                .filter { $0.isActive && $0.frame.minY <= 1 }
                .map(\.frame.maxY)
                .max() ?? 0
        }
        #endif
        return 0
    }
}
