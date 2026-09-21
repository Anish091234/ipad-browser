//
//  ControllerView.swift
//  DuoDeck
//
//  The lower half: the console body.
//
//  Three things can occupy it, and the switch between them is the reason this
//  view exists rather than the player view assembling controls directly:
//
//    1. Virtual controls (the usual case).
//    2. A DS touch panel with the controls pushed to the edges around it.
//    3. Nothing playable at all, because a physical pad is attached — in
//       which case covering a whole display in buttons nobody will touch is
//       waste, and it shows saves and stats instead.
//

import SwiftUI

// MARK: - The control surface

/// Lays out a `ControllerLayout` in normalised space.
struct ControllerView: View {
    let layout: ControllerLayout
    let inputs: InputManager
    let supported: Set<GameInput>

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                ForEach(layout.elements) { element in
                    view(for: element)
                        .scaleEffect(element.scale)
                        .position(
                            x: element.position.x * proxy.size.width,
                            y: element.position.y * proxy.size.height
                        )
                }
            }
        }
    }

    @ViewBuilder
    private func view(for element: ControlElement) -> some View {
        switch element.kind {
        case .dpad:
            DPadView(inputs: inputs, supported: supported)
        case .faceCluster:
            FaceButtonsView(inputs: inputs, supported: supported)
        case .button(let input):
            GameButtonView(
                input: input,
                inputs: inputs,
                // Start and Select are traditionally pill-shaped, and the
                // shape is a useful second signal alongside the label.
                isCapsule: input == .start || input == .select
            )
        case .shoulder(let input):
            ShoulderButtonView(
                input: input,
                inputs: inputs,
                side: (input == .l || input == .l2) ? .leading : .trailing
            )
        }
    }
}

// MARK: - The whole lower half

struct ControllerHalfView: View {
    @Environment(\.theme) private var theme
    @Environment(\.foldEffects) private var effects
    @Environment(\.divisionInfo) private var division

    let game: Game
    let core: any GameCore
    let layout: ControllerLayout
    let inputs: InputManager
    let saves: SaveStateManager

    /// True when the core drives a touch panel that belongs on this half.
    var showsTouchPanel: Bool

    var onEditLayout: () -> Void
    var onRequestMenu: () -> Void

    var body: some View {
        ZStack {
            theme.bodyGradient.ignoresSafeArea()

            // The body "warms up" as the device folds into a console pose.
            // Pure effect, driven by hinge angle, changing no layout.
            theme.accent.color
                .opacity(0.12 * effects.controllerGlow)
                .blendMode(.plusLighter)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            content
        }
        .overlay(alignment: .top) {
            // The menu handle sits at the hinge edge, and owns the only
            // downward-swipe gesture on this half. Scoping it to a strip is
            // what keeps it from stealing drags from the d-pad below.
            // When a division is active the system asks us to keep clear
            // of it; the handle is the one control close enough to care.
            HingeMenuHandle(onRequestMenu: onRequestMenu)
                .padding(.top, division.hasActiveDivision ? division.margins.top : 0)
        }
        .overlay(alignment: .top) {
            if inputs.isExternalControllerConnected {
                ExternalControllerBanner(name: inputs.externalControllerName)
                    .padding(.top, 26)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if inputs.isExternalControllerConnected {
            // A physical pad is attached: give the panel a job worth doing.
            CompanionPanel(game: game, saves: saves, onEditLayout: onEditLayout)
        } else if showsTouchPanel {
            DSTouchLayout(
                core: core,
                layout: layout,
                inputs: inputs,
                supported: core.supportedInputs
            )
        } else {
            ControllerView(
                layout: layout,
                inputs: inputs,
                supported: core.supportedInputs
            )
        }
    }
}

// MARK: - DS mode

/// The console's own touch panel, with the controls arranged around it.
///
/// On real hardware the lower panel *is* the touchscreen, so the buttons
/// cannot sit on top of it. They are moved to the margins and shrunk, and the
/// panel keeps its exact 4:3 aspect so touch coordinates stay truthful — a
/// stretched panel would make every stylus tap land in the wrong place.
private struct DSTouchLayout: View {
    let core: any GameCore
    let layout: ControllerLayout
    let inputs: InputManager
    let supported: Set<GameInput>

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                ControllerView(layout: layout, inputs: inputs, supported: supported)

                if let spec = core.videoSpec.screen(for: .secondary) {
                    let panel = panelSize(in: proxy.size, aspect: spec.aspectRatio)
                    ConsoleTouchPanel(spec: spec, core: core, inputs: inputs)
                        .frame(width: panel.width, height: panel.height)
                        .position(x: proxy.size.width / 2, y: proxy.size.height * 0.46)
                }
            }
        }
    }

    /// Largest rect of the correct aspect that fits the middle band, leaving
    /// room at the sides for the d-pad and face cluster.
    private func panelSize(in container: CGSize, aspect: CGFloat) -> CGSize {
        let availableWidth = container.width * 0.62
        let availableHeight = container.height * 0.72
        let byWidth = CGSize(width: availableWidth, height: availableWidth / aspect)
        if byWidth.height <= availableHeight { return byWidth }
        return CGSize(width: availableHeight * aspect, height: availableHeight)
    }
}

/// Renders a console screen and forwards touches to the core in that screen's
/// own normalised coordinates.
private struct ConsoleTouchPanel: View {
    @Environment(\.theme) private var theme

    let spec: ScreenSpec
    let core: any GameCore
    let inputs: InputManager

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                ConsoleScreenView(core: core, slot: spec.slot)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let point = CGPoint(
                            x: (value.location.x / proxy.size.width).clamped(to: 0...1),
                            y: (value.location.y / proxy.size.height).clamped(to: 0...1)
                        )
                        inputs.sendTouch(
                            ScreenTouch(location: point, isPressed: true),
                            to: spec.slot
                        )
                    }
                    .onEnded { _ in
                        inputs.sendTouch(nil, to: spec.slot)
                    }
            )
        }
        .background(theme.bezel.color)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(theme.bezel.color.opacity(0.8), lineWidth: 3)
        )
    }
}

// MARK: - External controller states

private struct ExternalControllerBanner: View {
    @Environment(\.theme) private var theme
    let name: String?

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "gamecontroller.fill")
            Text("\(name ?? "Controller") connected")
            Image(systemName: "checkmark")
        }
        .font(.system(size: 12, weight: .medium, design: .rounded))
        .foregroundStyle(theme.buttonLabel.color)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Capsule().fill(theme.buttonFace.color.opacity(0.85)))
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

/// What the lower half shows once it is no longer needed for controls.
private struct CompanionPanel: View {
    @Environment(\.theme) private var theme
    let game: Game
    let saves: SaveStateManager
    var onEditLayout: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(game.title)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                Text("\(game.system.displayName) · \(game.playtimeDescription)")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(theme.buttonLabel.color.opacity(0.6))
            }

            let states = saves.manualStates(for: game)
            if !states.isEmpty {
                Text("SAVE STATES")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(theme.buttonLabel.color.opacity(0.5))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(states.prefix(6)) { state in
                            SaveStateThumbnail(state: state, saves: saves)
                        }
                    }
                }
            }

            Spacer()

            Button(action: onEditLayout) {
                Label("Controller Layout", systemImage: "slider.horizontal.3")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
            }
            .buttonStyle(.bordered)
            .tint(theme.accent.color)
        }
        .foregroundStyle(theme.buttonLabel.color)
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The grab handle at the top of the controller half.
///
/// Placed against the hinge rather than in a corner: during play both thumbs
/// live over the controls, and the strip nearest the crease is the one piece
/// of the surface nothing else wants.
private struct HingeMenuHandle: View {
    @Environment(\.theme) private var theme
    var onRequestMenu: () -> Void

    var body: some View {
        Capsule()
            .fill(theme.buttonLabel.color.opacity(0.28))
            .frame(width: 46, height: 5)
            .padding(.top, 8)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 16)
                    .onEnded { value in
                        guard value.translation.height > 24,
                              abs(value.translation.width) < 70 else { return }
                        onRequestMenu()
                    }
            )
            .onTapGesture(perform: onRequestMenu)
            .accessibilityLabel("Game menu")
            .accessibilityHint("Opens the pause menu")
            .accessibilityAddTraits(.isButton)
    }
}
