//
//  GameDisplayView.swift
//  DuoDeck
//
//  Renders whatever a core produces, without knowing what the core is.
//
//  This is the payoff for the `GameRenderer` enum: a SpriteKit game and a raw
//  framebuffer both land here, and neither the player view nor the fold logic
//  has to care which one is running.
//

import SwiftUI
import SpriteKit

/// One console screen.
struct ConsoleScreenView: View {
    let core: any GameCore
    let slot: ScreenSlot

    var body: some View {
        switch core.renderer {
        case .scene(let scene):
            if let skScene = scene as? SKScene {
                SpriteView(
                    scene: skScene,
                    // Sibling order costs sorting work we do not need, and
                    // these scenes draw in explicit z order anyway.
                    options: [.ignoresSiblingOrder],
                    preferredFramesPerSecond: Int(core.videoSpec.framesPerSecond)
                )
            } else {
                MissingSignalView(reason: "This core's renderer is unavailable.")
            }

        case .framebuffer(let source):
            if let image = source.image(for: slot) {
                Image(decorative: image, scale: 1, orientation: .up)
                    .resizable()
                    // Nearest-neighbour. Pixel art smoothed by the compositor
                    // looks like a bad screenshot of itself.
                    .interpolation(.none)
                    .antialiased(false)
                    .aspectRatio(contentMode: .fit)
            } else {
                MissingSignalView(reason: "Waiting for the first frame…")
            }
        }
    }
}

/// The upper half: the game screen, plus the fold-driven depth effect.
struct GameDisplayView: View {
    @Environment(\.theme) private var theme
    @Environment(\.foldEffects) private var effects

    let core: any GameCore

    var body: some View {
        ZStack {
            theme.bezel.color.ignoresSafeArea()

            screenContent
                .aspectRatio(aspectRatio, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .padding(12)
                // The "screen standing up" effect. Scale and shadow only —
                // the frame the system gave us is untouched, so this cannot
                // fight the arrangement.
                .scaleEffect(1 - 0.04 * effects.screenParallax)
                .shadow(
                    color: .black.opacity(0.55 * effects.screenParallax),
                    radius: 22 * effects.screenParallax,
                    y: 10 * effects.screenParallax
                )
                .avoidsOcclusions()
        }
        // Fades out as the device approaches closed rather than snapping off.
        .overlay(Color.black.opacity(effects.dimming).ignoresSafeArea().allowsHitTesting(false))
        .animation(.easeOut(duration: 0.18), value: effects)
    }

    /// On a dual-screen core this half shows the top panel; on everything else
    /// it is the only panel.
    private var aspectRatio: CGFloat {
        core.videoSpec.screen(for: .primary)?.aspectRatio ?? (4.0 / 3.0)
    }

    @ViewBuilder
    private var screenContent: some View {
        ConsoleScreenView(core: core, slot: .primary)
    }
}

private struct MissingSignalView: View {
    @Environment(\.theme) private var theme
    let reason: String

    var body: some View {
        ZStack {
            Color.black
            VStack(spacing: 8) {
                Image(systemName: "display.trianglebadge.exclamationmark")
                    .font(.system(size: 26))
                Text(reason)
                    .font(.system(size: 12, design: .rounded))
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(.white.opacity(0.5))
            .padding()
        }
    }
}
