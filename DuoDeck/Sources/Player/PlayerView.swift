//
//  PlayerView.swift
//  DuoDeck
//
//  Game on top, console body underneath, fold between them.
//
//  The whole app exists for this screen. Note what it does *not* do: it never
//  measures the fold, never checks a hinge angle to decide where anything
//  goes, and has no `if isFolded` branch. `DuoArrangement` hands the two
//  halves to the system and the system places them around the division. The
//  hinge angle only ever reaches the effects layer.
//

import SwiftUI
import UIKit

struct PlayerView: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    let game: Game

    @State private var core: (any GameCore)?
    @State private var launchError: String?
    @State private var showingPauseMenu = false
    @State private var showingEditor = false
    @State private var sessionStart: Date?
    @State private var pausedByFold = false

    /// Checkpointed periodically rather than only on exit, so a crash or a
    /// force-quit does not throw away an hour of playtime.
    @State private var checkpointTimer: Timer?

    var body: some View {
        ZStack {
            if let core {
                playing(core: core)
            } else if let launchError {
                LaunchFailureView(message: launchError) { dismiss() }
            } else {
                ProgressView().tint(app.theme.accent.color)
            }
        }
        .environment(\.theme, app.theme)
        .statusBarHidden()
        // The whole point of the app: the screen must not sleep while a game
        // is on, including when the player is reading a menu on screen.
        .persistentSystemOverlays(.hidden)
        .task { launch() }
        .onDisappear(perform: teardown)
    }

    // MARK: Playing

    private func playing(core: any GameCore) -> some View {
        let effects = FoldEffects(status: app.hinge.status,
                                  angleDegrees: app.hinge.angleDegrees)

        return ReadsDivision {
            DuoArrangement(primaryRatio: 0.5) {
                GameDisplayView(core: core)
            } secondary: {
                ControllerHalfView(
                    game: game,
                    core: core,
                    layout: layout(for: core),
                    inputs: app.inputs,
                    saves: app.saves,
                    showsTouchPanel: showsTouchPanel(for: core),
                    onEditLayout: { showingEditor = true },
                    onRequestMenu: {
                        pause()
                        showingPauseMenu = true
                    }
                )
            }
        }
        .environment(\.foldEffects, effects)
        .ignoresSafeArea(.container, edges: .bottom)
        .sheet(isPresented: $showingPauseMenu) {
            PauseMenuView(
                game: game,
                core: core,
                saves: app.saves,
                onResume: resume,
                onReset: { core.reset() },
                onEditLayout: { showingEditor = true },
                onExit: exit,
                onScreenshot: { takeScreenshot(core: core) }
            )
            .environment(\.theme, app.theme)
        }
        .fullScreenCover(isPresented: $showingEditor) {
            ControllerEditor(
                game: game,
                supported: core.supportedInputs,
                store: app.layouts,
                inputs: app.inputs
            )
            .environment(\.theme, app.theme)
        }
    }

    // MARK: Layout choices

    private func layout(for core: any GameCore) -> ControllerLayout {
        let base = showsTouchPanel(for: core)
            ? app.layouts.layout(for: game, dsTouchMode: true)
            : app.layouts.layout(for: game)
        return base.filtered(to: core.supportedInputs)
    }

    /// DS mode: the console's own touch panel takes over the lower half.
    private func showsTouchPanel(for core: any GameCore) -> Bool {
        core.videoSpec.isDualScreen
            && app.settings.dsTouchPanelMode
            && !app.inputs.isExternalControllerConnected
    }

    // MARK: Lifecycle

    private func launch() {
        guard core == nil else { return }
        do {
            let launched = try app.cores.launch(game)
            app.inputs.core = launched
            core = launched
            sessionStart = .now
            startCheckpointing()
            wireHinge()
            restoreQuickResumeIfAvailable(into: launched)
        } catch {
            launchError = error.localizedDescription
        }
    }

    /// Continue Playing means continuing, not restarting. If an autosave
    /// exists it is loaded silently — a prompt here would be a question with
    /// only one sensible answer.
    private func restoreQuickResumeIfAvailable(into core: any GameCore) {
        guard app.settings.quickResume,
              let autosave = app.saves.autosave(for: game) else { return }
        try? app.saves.load(autosave, into: core)
    }

    private func wireHinge() {
        app.hinge.onClose = {
            guard app.settings.pauseOnClose else { return }
            pausedByFold = true
            pause()
            // Mirror the physical lid into the DS lid input for games that
            // read it.
            app.inputs.setLidClosed(true)
        }
        app.hinge.onOpen = {
            app.inputs.setLidClosed(false)
            // Only auto-resume what the fold paused. If the player paused
            // deliberately, opening the device must not override that.
            guard pausedByFold, !showingPauseMenu else { return }
            pausedByFold = false
            resume()
        }
    }

    private func pause() {
        core?.pause()
        // Every held input is released. Otherwise the game resumes with a
        // direction stuck down, which reads as a bug in the game.
        app.inputs.releaseAll()
        checkpointPlaytime()
    }

    private func resume() {
        core?.resume()
        sessionStart = .now
    }

    private func exit() {
        teardown()
        dismiss()
    }

    private func teardown() {
        guard let core else { return }

        if app.settings.quickResume {
            try? app.saves.save(core: core, for: game, isAutosave: true)
        }

        checkpointPlaytime()
        stopCheckpointing()

        app.hinge.onClose = nil
        app.hinge.onOpen = nil
        app.inputs.releaseAll()
        app.inputs.core = nil
        app.cores.stop()
        self.core = nil
    }

    // MARK: Playtime

    private func startCheckpointing() {
        checkpointTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            Task { @MainActor in checkpointPlaytime() }
        }
    }

    private func stopCheckpointing() {
        checkpointTimer?.invalidate()
        checkpointTimer = nil
    }

    private func checkpointPlaytime() {
        guard let start = sessionStart else { return }
        app.library.recordSession(for: game.id, seconds: Date.now.timeIntervalSince(start))
        sessionStart = .now
    }

    // MARK: Screenshot

    private func takeScreenshot(core: any GameCore) {
        guard let png = core.captureScreenshot(),
              let image = UIImage(data: png) else { return }
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
    }
}

private struct LaunchFailureView: View {
    @Environment(\.theme) private var theme
    let message: String
    var onDismiss: () -> Void

    var body: some View {
        ZStack {
            theme.bodyGradient.ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 34))
                Text("Can't start this game")
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                Text(message)
                    .font(.system(size: 13, design: .rounded))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(theme.buttonLabel.color.opacity(0.7))
                Button("Back to Library", action: onDismiss)
                    .buttonStyle(.borderedProminent)
                    .tint(theme.accent.color)
            }
            .foregroundStyle(theme.buttonLabel.color)
            .padding(36)
        }
    }
}
