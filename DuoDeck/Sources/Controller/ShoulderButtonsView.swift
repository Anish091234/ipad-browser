//
//  ShoulderButtonsView.swift
//  DuoDeck
//

import SwiftUI

/// L / R / L2 / R2.
///
/// Wide and short rather than round, because a shoulder is pressed by the
/// side of an index finger rather than the tip of a thumb, and a wide target
/// is far more forgiving of that.
struct ShoulderButtonView: View {
    @Environment(\.theme) private var theme
    let input: GameInput
    let inputs: InputManager
    /// Corners are rounded away from the screen edge, so L hugs the left.
    var side: HorizontalEdge = .leading

    var width: CGFloat = 78
    var height: CGFloat = 34

    @State private var isPressed = false

    var body: some View {
        let held = isPressed || inputs.pressed.contains(input)

        shape
            .fill(held ? theme.buttonPressed.color : theme.buttonFace.color)
            .overlay(
                Text(input.displayName)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(theme.buttonLabel.color)
            )
            .frame(width: width, height: height)
            .scaleEffect(held ? 0.95 : 1)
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
            .accessibilityLabel("\(input.displayName) shoulder button")
    }

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: side == .leading ? 6 : 16,
            bottomLeadingRadius: side == .leading ? 6 : 16,
            bottomTrailingRadius: side == .leading ? 16 : 6,
            topTrailingRadius: side == .leading ? 16 : 6
        )
    }

    private func release() {
        guard isPressed else { return }
        isPressed = false
        inputs.release(input)
    }
}
