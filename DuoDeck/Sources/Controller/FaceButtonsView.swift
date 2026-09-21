//
//  FaceButtonsView.swift
//  DuoDeck
//

import SwiftUI

/// A single round control. Used for face buttons and for Start/Select.
///
/// The press animation is deliberately small — 0.92 scale and a slight drop.
/// Combined with the haptic it reads as a physical depression; much more than
/// that and it reads as a cartoon.
struct GameButtonView: View {
    @Environment(\.theme) private var theme
    let input: GameInput
    let inputs: InputManager

    var diameter: CGFloat = 58
    var label: String?
    var isCapsule: Bool = false

    @State private var isPressed = false

    var body: some View {
        let held = isPressed || inputs.pressed.contains(input)

        shape
            .fill(held ? theme.buttonPressed.color : theme.buttonFace.color)
            .overlay(shape.stroke(theme.bezel.color.opacity(0.35), lineWidth: 1))
            .overlay(
                Text(label ?? input.displayName)
                    .font(.system(size: isCapsule ? 11 : diameter * 0.36,
                                  weight: .semibold, design: .rounded))
                    .foregroundStyle(theme.buttonLabel.color)
            )
            .frame(width: isCapsule ? diameter * 1.6 : diameter,
                   height: isCapsule ? diameter * 0.42 : diameter)
            .scaleEffect(held ? 0.92 : 1)
            .offset(y: held ? 1.5 : 0)
            .animation(.spring(response: 0.15, dampingFraction: 0.6), value: held)
            .contentShape(shape)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !isPressed else { return }
                        isPressed = true
                        inputs.press(input)
                    }
                    .onEnded { _ in release() }
            )
            .onDisappear(perform: release)
            .accessibilityLabel(input.displayName)
            .accessibilityAddTraits(.isButton)
    }

    private var shape: AnyShape {
        isCapsule ? AnyShape(Capsule()) : AnyShape(Circle())
    }

    private func release() {
        guard isPressed else { return }
        isPressed = false
        inputs.release(input)
    }
}

/// The A/B/X/Y diamond.
///
/// Arranged in the Nintendo positions the brief drew: X top, Y left, A right,
/// B bottom. Cores that do not read X and Y simply get a two-button cluster
/// rather than a diamond with dead corners.
struct FaceButtonsView: View {
    let inputs: InputManager
    let supported: Set<GameInput>

    var size: CGFloat = 148

    var body: some View {
        let diameter = size * 0.38
        let offset = size * 0.28

        ZStack {
            if supported.contains(.x) {
                button(.x, diameter: diameter).offset(y: -offset)
            }
            if supported.contains(.y) {
                button(.y, diameter: diameter).offset(x: -offset)
            }
            if supported.contains(.a) {
                button(.a, diameter: diameter).offset(x: offset)
            }
            if supported.contains(.b) {
                button(.b, diameter: diameter).offset(y: offset)
            }
        }
        .frame(width: size, height: size)
    }

    private func button(_ input: GameInput, diameter: CGFloat) -> some View {
        GameButtonView(input: input, inputs: inputs, diameter: diameter)
    }
}
