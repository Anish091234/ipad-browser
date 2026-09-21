//
//  DPadView.swift
//  DuoDeck
//
//  One pad, one gesture.
//
//  The obvious implementation is four buttons in a cross. It is also wrong:
//  four buttons cannot produce a diagonal, and they cannot be rolled through
//  the way a thumb actually moves on a d-pad. So this is a single hit area
//  that resolves a touch *position* into a direction set, with a dead zone in
//  the middle and generous diagonal wedges. Rolling from Up to Up+Right to
//  Right works without lifting, which is how the games this app runs expect to
//  be played.
//

import SwiftUI

struct DPadView: View {
    @Environment(\.theme) private var theme
    let inputs: InputManager
    /// Directions this core actually reads.
    let supported: Set<GameInput>

    var size: CGFloat = 132

    /// Fraction of the radius that registers as "no direction".
    private let deadZone: CGFloat = 0.22

    @State private var active: Set<GameInput> = []

    var body: some View {
        ZStack {
            crossShape
                .fill(theme.buttonFace.color)
                .overlay(crossShape.stroke(theme.bezel.color.opacity(0.4), lineWidth: 1))

            // Lit segments follow the live direction set, so the player can
            // see a diagonal being held.
            ForEach(Array(active), id: \.self) { direction in
                segment(for: direction)
                    .fill(theme.buttonPressed.color)
            }

            Circle()
                .fill(theme.bezel.color.opacity(0.35))
                .frame(width: size * 0.22, height: size * 0.22)
        }
        .frame(width: size, height: size)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in update(for: value.location) }
                .onEnded { _ in clear() }
        )
        // A pad left held when the view disappears is a stuck direction in the
        // core, which looks like a crash to the player.
        .onDisappear(perform: clear)
        .accessibilityLabel("Directional pad")
    }

    // MARK: Direction resolution

    private func update(for location: CGPoint) {
        let center = CGPoint(x: size / 2, y: size / 2)
        let dx = location.x - center.x
        let dy = location.y - center.y
        let radius = size / 2

        guard hypot(dx, dy) > radius * deadZone else {
            apply([])
            return
        }

        // Wedges rather than quadrants: a touch counts as diagonal whenever
        // both axes are meaningfully engaged, which widens the diagonal target
        // well past the 45-degree line where it would otherwise sit.
        var directions: Set<GameInput> = []
        let magnitude = max(abs(dx), abs(dy))
        let diagonalThreshold = magnitude * 0.4

        if dy < 0 && abs(dy) > diagonalThreshold { directions.insert(.up) }
        if dy > 0 && abs(dy) > diagonalThreshold { directions.insert(.down) }
        if dx < 0 && abs(dx) > diagonalThreshold { directions.insert(.left) }
        if dx > 0 && abs(dx) > diagonalThreshold { directions.insert(.right) }

        apply(directions.intersection(supported.isEmpty ? directions : supported))
    }

    private func apply(_ directions: Set<GameInput>) {
        guard directions != active else { return }

        for released in active.subtracting(directions) {
            inputs.release(released)
        }
        for newly in directions.subtracting(active) {
            inputs.press(newly)
        }
        active = directions
    }

    private func clear() {
        apply([])
    }

    // MARK: Shapes

    private var crossShape: some Shape {
        DPadCross(armRatio: 0.34)
    }

    private func segment(for direction: GameInput) -> some Shape {
        DPadSegment(direction: direction, armRatio: 0.34)
    }
}

/// The plus-sign outline.
private struct DPadCross: Shape {
    var armRatio: CGFloat

    func path(in rect: CGRect) -> Path {
        let arm = rect.width * armRatio
        let inset = (rect.width - arm) / 2
        var path = Path()
        path.addRoundedRect(
            in: CGRect(x: inset, y: 0, width: arm, height: rect.height),
            cornerSize: CGSize(width: arm * 0.28, height: arm * 0.28)
        )
        path.addRoundedRect(
            in: CGRect(x: 0, y: inset, width: rect.width, height: arm),
            cornerSize: CGSize(width: arm * 0.28, height: arm * 0.28)
        )
        return path
    }
}

/// One lit arm of the cross.
private struct DPadSegment: Shape {
    var direction: GameInput
    var armRatio: CGFloat

    func path(in rect: CGRect) -> Path {
        let arm = rect.width * armRatio
        let inset = (rect.width - arm) / 2
        let length = rect.height / 2 - arm * 0.3

        let frame: CGRect = switch direction {
        case .up:    CGRect(x: inset, y: 0, width: arm, height: length)
        case .down:  CGRect(x: inset, y: rect.height - length, width: arm, height: length)
        case .left:  CGRect(x: 0, y: inset, width: length, height: arm)
        case .right: CGRect(x: rect.width - length, y: inset, width: length, height: arm)
        default:     .zero
        }

        return Path(roundedRect: frame,
                    cornerSize: CGSize(width: arm * 0.28, height: arm * 0.28))
    }
}
