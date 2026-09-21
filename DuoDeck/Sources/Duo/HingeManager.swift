//
//  HingeManager.swift
//  DuoDeck
//
//  Wraps `onHingeChange` (Tech Talk 111464) into one observable object.
//
//  Read the header of DuoLayout.swift first: the angle this object publishes
//  must never be used to pick a layout. It exists for two things —
//  continuous effects (FoldEffects.swift) and discrete lifecycle events like
//  "the lid just closed, pause the game".
//

import SwiftUI
import Observation

/// Discrete fold state, mirrored from the system so the rest of the app never
/// has to import or `#available`-check the Duo types.
enum FoldStatus: Equatable {
    /// No folding hardware, or the system reported no hinge. Every existing
    /// iPhone lands here.
    case unsupported
    case closed
    case partiallyOpen
    case fullyOpen
}

@Observable
@MainActor
final class HingeManager {

    /// Discrete hinge state.
    private(set) var status: FoldStatus = .unsupported

    /// Continuous hinge angle in degrees. 180 is flat.
    ///
    /// Only meaningful when `status == .partiallyOpen`; the system reports a
    /// stale or pinned value otherwise, so effects should gate on status.
    private(set) var angleDegrees: Double = 180

    /// True once the device has reported a hinge at least once. Lets the UI
    /// show Duo-specific affordances without guessing from the model name.
    private(set) var hasHinge: Bool = false

    /// Fires when the device closes. PlayerView subscribes to auto-pause.
    var onClose: (() -> Void)?

    /// Fires when the device reopens after being closed.
    var onOpen: (() -> Void)?

    func update(status newStatus: FoldStatus, angleDegrees newAngle: Double) {
        let wasClosed = (status == .closed)

        if newStatus != .unsupported {
            hasHinge = true
        }
        status = newStatus
        angleDegrees = newAngle

        if newStatus == .closed && !wasClosed {
            onClose?()
        } else if wasClosed && newStatus != .closed {
            onOpen?()
        }
    }
}

// MARK: - Plumbing

extension View {
    /// Feeds system hinge updates into a `HingeManager`.
    ///
    /// Attach once, at the root. `onHingeChange` only fires on *change*, so a
    /// manager starts at `.unsupported` and stays there on hardware without a
    /// hinge — which is the correct answer, not a missing one.
    func tracksHinge(_ manager: HingeManager) -> some View {
        modifier(HingeTrackingModifier(manager: manager))
    }
}

private struct HingeTrackingModifier: ViewModifier {
    let manager: HingeManager

    func body(content: Content) -> some View {
        #if DUODECK_DUO_SDK
        if #available(iOS 27.1, *) {
            content.onHingeChange { _, context in
                // `context.hinge` is nil on every non-folding device. This
                // guard is load-bearing, not defensive noise.
                guard let hinge = context.hinge else {
                    manager.update(status: .unsupported, angleDegrees: 180)
                    return
                }
                manager.update(
                    status: FoldStatus(hinge.status),
                    angleDegrees: hinge.angle.degrees
                )
            }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

#if DUODECK_DUO_SDK
@available(iOS 27.1, *)
extension FoldStatus {
    init(_ status: DeviceHinge.Status) {
        switch status {
        case .closed: self = .closed
        case .partiallyOpen: self = .partiallyOpen
        case .fullyOpen: self = .fullyOpen
        @unknown default: self = .unsupported
        }
    }
}
#endif
