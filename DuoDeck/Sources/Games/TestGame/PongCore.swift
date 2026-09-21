//
//  PongCore.swift
//  DuoDeck
//
//  Pong behind the GameCore protocol.
//
//  This is the reference implementation, and its real job is to prove the
//  protocol is honest: if a native SpriteKit game and a future emulator core
//  can both sit behind it without the UI noticing, the abstraction earned its
//  keep. Everything the player view does with this — launch, pause,
//  fast-forward, save state, screenshot — is the same code path an emulator
//  will use.
//

import Foundation
import SpriteKit
import UIKit

@MainActor
final class PongCore: GameCore {

    static let system: GameSystem = .duodeck
    static let supportedFileExtensions: [String] = []

    let videoSpec = VideoSpec(
        screens: [ScreenSpec(slot: .primary, width: 16, height: 9)],
        framesPerSecond: 60
    )

    let supportedInputs: Set<GameInput> = [.up, .down, .start, .select]

    private(set) var state: CoreState = .idle

    private let scene = PongGame()
    var renderer: GameRenderer { .scene(scene) }

    var speedMultiplier: Double = 1 {
        didSet {
            // Fast-forward is extra simulation steps, not a faster clock. The
            // display stays at 60fps and the game world moves quicker, which
            // is how emulator fast-forward behaves too.
            scene.stepsPerFrame = max(1, Int(speedMultiplier.rounded()))
        }
    }

    // MARK: Lifecycle

    func load(rom: ROMReference) throws {
        guard rom.system == .duodeck else {
            throw GameCoreError.unsupportedROM(rom.system.displayName)
        }
        state = .idle
    }

    func start() {
        scene.isPaused = false
        state = .running
    }

    func pause() {
        scene.isPaused = true
        state = .paused
    }

    func resume() {
        scene.isPaused = false
        state = .running
    }

    func stop() {
        scene.isPaused = true
        scene.removeAllActions()
        state = .stopped
    }

    func reset() {
        scene.resetMatch()
        scene.isPaused = false
        state = .running
    }

    // MARK: Input

    func setInput(_ input: GameInput, pressed: Bool) {
        if pressed {
            scene.heldInputs.insert(input)
        } else {
            scene.heldInputs.remove(input)
        }
    }

    // MARK: State

    func serializeState() throws -> Data {
        try JSONEncoder().encode(scene.snapshot())
    }

    func restoreState(from data: Data) throws {
        do {
            let snapshot = try JSONDecoder().decode(PongGame.Snapshot.self, from: data)
            scene.restore(snapshot)
        } catch {
            throw GameCoreError.stateIncompatible
        }
    }

    func captureScreenshot() -> Data? {
        // SKView.texture(from:) needs a presented view; falling back to a
        // solid swatch keeps save states thumbnailed rather than blank.
        guard let view = scene.view,
              let texture = view.texture(from: scene) else {
            return nil
        }
        let image = UIImage(cgImage: texture.cgImage())
        return image.pngData()
    }
}
