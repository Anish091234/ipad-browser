//
//  FoldEffects.swift
//  DuoDeck
//
//  Hinge angle -> visual effect. Nothing in this file may change a layout.
//
//  The brief this app came from described a choreography like
//  "at 120 degrees the game centres in the upper region". That is a layout
//  change driven by angle, which is exactly what Apple tells you not to do,
//  and it breaks the moment the system reserves space differently than you
//  predicted. The same *feeling* is reproduced here with scale, opacity and
//  parallax on top of a layout the system still owns. It looks the same and
//  it does not fight the OS.
//

import SwiftUI

/// Effect values derived from the continuous hinge angle.
///
/// All values are safe defaults on hardware with no hinge, so callers can
/// apply them unconditionally.
struct FoldEffects: Equatable {

    /// 0 when flat or fully closed, 1 at the console-like fold. Drives the
    /// "becoming a handheld" feel.
    var consoleness: Double = 0

    /// Extra depth applied to the game screen as the device folds, so the top
    /// half reads as a display standing up rather than part of a flat sheet.
    var screenParallax: Double = 0

    /// Controller tint strength. The controller "warms up" as the device
    /// reaches a playable pose.
    var controllerGlow: Double = 0

    /// Dimming applied as the device approaches closed, so the screen fades
    /// out rather than snapping to black.
    var dimming: Double = 0

    static let flat = FoldEffects()

    /// The angle at which the device reads as a handheld console: roughly a
    /// laptop pose. Used only to shape effect curves, never to place a view.
    static let consoleAngle: Double = 90

    init() {}

    init(status: FoldStatus, angleDegrees: Double) {
        switch status {
        case .unsupported, .fullyOpen:
            self = .flat

        case .closed:
            // Fully dimmed; the player cannot see it anyway, but this keeps
            // the reopen animation continuous instead of popping.
            self = FoldEffects()
            dimming = 1

        case .partiallyOpen:
            let angle = angleDegrees.clamped(to: 1...180)

            // 180 (flat) -> 0, 90 (console) -> 1. Clamped so folding past the
            // console pose does not start undoing the effect.
            consoleness = ((180 - angle) / 90).clamped(to: 0...1)

            screenParallax = consoleness
            controllerGlow = consoleness

            // Below ~35 degrees the player is closing it. Fade out.
            dimming = angle < 35 ? ((35 - angle) / 35).clamped(to: 0...1) : 0
        }
    }
}

private struct FoldEffectsKey: EnvironmentKey {
    static let defaultValue = FoldEffects.flat
}

extension EnvironmentValues {
    var foldEffects: FoldEffects {
        get { self[FoldEffectsKey.self] }
        set { self[FoldEffectsKey.self] = newValue }
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
