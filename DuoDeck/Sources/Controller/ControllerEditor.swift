//
//  ControllerEditor.swift
//  DuoDeck
//
//  Drag the controls wherever you want them.
//
//  Editing happens on the controller half itself, at full size, with the game
//  still visible above — not in a shrunken preview on a settings screen. The
//  only way to know whether a d-pad is in the right place is to put your thumb
//  where it will actually be.
//

import SwiftUI

struct ControllerEditor: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    let game: Game
    let supported: Set<GameInput>
    let store: ControllerLayoutStore
    let inputs: InputManager

    @State private var layout: ControllerLayout
    @State private var selection: UUID?
    @State private var showingSaveScope = false

    init(game: Game,
         supported: Set<GameInput>,
         store: ControllerLayoutStore,
         inputs: InputManager) {
        self.game = game
        self.supported = supported
        self.store = store
        self.inputs = inputs
        _layout = State(initialValue: store.layout(for: game).filtered(to: supported))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            editingSurface
            footer
        }
        .background(theme.bodyGradient.ignoresSafeArea())
        .confirmationDialog("Apply this layout to…",
                            isPresented: $showingSaveScope,
                            titleVisibility: .visible) {
            Button("Only \(game.title)") {
                store.save(layout, for: game, scope: .thisGame)
                dismiss()
            }
            Button("All \(game.system.displayName) games") {
                store.save(layout, for: game, scope: .allGamesOnSystem)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: Surface

    private var editingSurface: some View {
        GeometryReader { proxy in
            ZStack {
                grid

                ForEach(layout.elements) { element in
                    EditableControl(
                        element: element,
                        isSelected: selection == element.id,
                        supported: supported,
                        inputs: inputs
                    )
                    .position(
                        x: element.position.x * proxy.size.width,
                        y: element.position.y * proxy.size.height
                    )
                    .gesture(dragGesture(for: element, in: proxy.size))
                    .onTapGesture { selection = element.id }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { selection = nil }
        }
    }

    private func dragGesture(for element: ControlElement, in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                guard let index = layout.elements.firstIndex(where: { $0.id == element.id }) else { return }
                selection = element.id

                // Clamped to 0.05...0.95 so a control can never be dragged
                // fully off the surface and become unreachable.
                layout.elements[index].position = CGPoint(
                    x: (value.location.x / size.width).clamped(to: 0.05...0.95),
                    y: (value.location.y / size.height).clamped(to: 0.05...0.95)
                )
            }
    }

    /// A faint grid, because "roughly symmetrical" is very hard to eyeball on
    /// a surface with no edges to measure against.
    private var grid: some View {
        GeometryReader { proxy in
            Path { path in
                let columns = 8
                let rows = 6
                for column in 1..<columns {
                    let x = proxy.size.width * CGFloat(column) / CGFloat(columns)
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: proxy.size.height))
                }
                for row in 1..<rows {
                    let y = proxy.size.height * CGFloat(row) / CGFloat(rows)
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: proxy.size.width, y: y))
                }
            }
            .stroke(theme.buttonLabel.color.opacity(0.08), lineWidth: 1)
        }
    }

    // MARK: Chrome

    private var header: some View {
        HStack {
            Button("Cancel") { dismiss() }
            Spacer()
            Text("Edit Controller")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
            Spacer()
            Button("Save") { showingSaveScope = true }
                .fontWeight(.semibold)
        }
        .tint(theme.accent.color)
        .foregroundStyle(theme.buttonLabel.color)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var footer: some View {
        VStack(spacing: 12) {
            if let selection,
               let index = layout.elements.firstIndex(where: { $0.id == selection }) {
                HStack {
                    Text(layout.elements[index].kind.displayName)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                    Spacer()
                    Text("Size")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(theme.buttonLabel.color.opacity(0.6))
                    Slider(
                        value: Binding(
                            get: { layout.elements[index].scale },
                            set: { layout.elements[index].scale = $0 }
                        ),
                        in: 0.7...1.5
                    )
                    .frame(width: 160)
                }
            } else {
                Text("Drag a control to move it. Tap one to resize it.")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(theme.buttonLabel.color.opacity(0.6))
            }

            Button("Reset to Default") {
                layout = .standard(for: game.system).filtered(to: supported)
                selection = nil
            }
            .font(.system(size: 12, design: .rounded))
            .tint(theme.accent.color)
        }
        .foregroundStyle(theme.buttonLabel.color)
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
    }
}

/// A control rendered for editing: same visuals, but inert, so dragging it
/// never fires the input it represents.
private struct EditableControl: View {
    @Environment(\.theme) private var theme

    let element: ControlElement
    let isSelected: Bool
    let supported: Set<GameInput>
    let inputs: InputManager

    var body: some View {
        control
            .scaleEffect(element.scale)
            .allowsHitTesting(false)
            .padding(6)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(theme.accent.color,
                            style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                    .opacity(isSelected ? 1 : 0)
            )
    }

    @ViewBuilder
    private var control: some View {
        switch element.kind {
        case .dpad:
            DPadView(inputs: inputs, supported: supported)
        case .faceCluster:
            FaceButtonsView(inputs: inputs, supported: supported)
        case .button(let input):
            GameButtonView(input: input, inputs: inputs,
                           isCapsule: input == .start || input == .select)
        case .shoulder(let input):
            ShoulderButtonView(input: input, inputs: inputs,
                               side: (input == .l || input == .l2) ? .leading : .trailing)
        }
    }
}
