//
//  GameInput.swift
//  DuoDeck
//
//  The one vocabulary every layer speaks.
//
//  Note the name. The original sketch called this `GameButton` and *also*
//  called the SwiftUI button view `GameButton`. That collides, and worse, it
//  encourages passing view types into core code. The rule here: `GameInput` is
//  data and crosses every boundary; anything named `...View` is SwiftUI and
//  never leaves the UI layer.
//

import Foundation
import CoreGraphics

/// A logical control, independent of how it was produced (touch, MFi pad,
/// keyboard) and of which system consumes it.
enum GameInput: String, Codable, CaseIterable, Hashable, Sendable {
    case up, down, left, right
    case a, b, x, y
    case l, r, l2, r2
    case start, select
    /// Console-level, not game-level: the DS lid. Some DS games read it.
    case lid

    var displayName: String {
        switch self {
        case .up: "Up"
        case .down: "Down"
        case .left: "Left"
        case .right: "Right"
        case .a: "A"
        case .b: "B"
        case .x: "X"
        case .y: "Y"
        case .l: "L"
        case .r: "R"
        case .l2: "L2"
        case .r2: "R2"
        case .start: "Start"
        case .select: "Select"
        case .lid: "Lid"
        }
    }

    var isDirectional: Bool {
        switch self {
        case .up, .down, .left, .right: true
        default: false
        }
    }

    var isFace: Bool {
        switch self {
        case .a, .b, .x, .y: true
        default: false
        }
    }

    var isShoulder: Bool {
        switch self {
        case .l, .r, .l2, .r2: true
        default: false
        }
    }

    /// How hard this control should feel. Drives haptics and the press
    /// animation, so a d-pad tick reads differently from a Start press.
    var feel: InputFeel {
        switch self {
        case .up, .down, .left, .right: .tick
        case .a, .b, .x, .y: .impact
        case .l, .r, .l2, .r2: .shoulder
        case .start: .heavy
        case .select, .lid: .soft
        }
    }
}

/// The tactile character of a control. Mapped to a Core Haptics pattern in
/// HapticsEngine.
enum InputFeel: Sendable {
    case tick      // crisp, short — d-pad
    case impact    // face buttons
    case shoulder  // broader, duller
    case heavy     // Start
    case soft      // Select
}

/// A touch delivered to a console's own touchscreen (the DS bottom panel),
/// as opposed to a touch on one of our virtual buttons.
struct ScreenTouch: Equatable, Sendable {
    /// Normalised 0...1 in the console screen's own coordinate space, origin
    /// top-left. Cores convert to native pixels themselves — the UI must never
    /// need to know that a DS screen is 256x192.
    var location: CGPoint
    var isPressed: Bool
}
