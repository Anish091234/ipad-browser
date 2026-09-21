//
//  InputManager.swift
//  DuoDeck
//
//  Everything that can press a button funnels through here on its way to a
//  core: on-screen controls, physical pads, and the hinge.
//
//  One hub rather than direct wiring buys three things that are painful to
//  retrofit: a single place to de-duplicate simultaneous sources (thumb and
//  pad both holding Right), a single place to fire haptics so they cannot
//  double up, and a guaranteed release of every held input when a game is
//  paused or torn down.
//

import Foundation
import Observation

@Observable
@MainActor
final class InputManager {

    /// Currently held inputs, whatever the source. The controller UI reads
    /// this to draw pressed states, so a physical pad lights up the on-screen
    /// buttons too.
    private(set) var pressed: Set<GameInput> = []

    /// Per-input reference counting. Without it, releasing the thumb while the
    /// pad still holds Right would tell the core to release.
    private var holders: [GameInput: Set<InputSource>] = [:]

    private let haptics: HapticsEngine
    private let external: ExternalControllerManager

    /// The core receiving input. Set by PlayerView on launch, cleared on exit.
    weak var core: (any GameCore)?

    init(haptics: HapticsEngine, external: ExternalControllerManager) {
        self.haptics = haptics
        self.external = external

        external.handler = { [weak self] input, isPressed in
            self?.set(input, pressed: isPressed, from: .external)
        }
    }

    enum InputSource: Hashable {
        case touch
        case external
        case system
    }

    // MARK: Buttons

    func set(_ input: GameInput, pressed isPressed: Bool, from source: InputSource) {
        var sources = holders[input] ?? []
        let wasHeld = !sources.isEmpty

        if isPressed {
            sources.insert(source)
        } else {
            sources.remove(source)
        }
        holders[input] = sources.isEmpty ? nil : sources

        let isHeld = !sources.isEmpty
        guard isHeld != wasHeld else { return }

        if isHeld {
            pressed.insert(input)
            // Only touch gets haptics. A physical pad has its own feedback,
            // and buzzing the phone in your pocket would be absurd.
            if source == .touch {
                haptics.play(input.feel)
            }
        } else {
            pressed.remove(input)
        }

        core?.setInput(input, pressed: isHeld)
    }

    func press(_ input: GameInput) { set(input, pressed: true, from: .touch) }
    func release(_ input: GameInput) { set(input, pressed: false, from: .touch) }

    // MARK: Console touchscreen

    /// Forwards a touch on a console's own screen (the DS lower panel).
    func sendTouch(_ touch: ScreenTouch?, to slot: ScreenSlot) {
        core?.setTouch(touch, on: slot)
    }

    // MARK: Lifecycle

    /// Drops every held input. Called on pause, on exit, and when the device
    /// closes — otherwise a game resumes with a direction still stuck down.
    func releaseAll() {
        for input in pressed {
            core?.setInput(input, pressed: false)
        }
        pressed.removeAll()
        holders.removeAll()
        core?.setTouch(nil, on: .secondary)
    }

    /// Mirrors the physical lid into the DS lid input, which some games read.
    func setLidClosed(_ closed: Bool) {
        set(.lid, pressed: closed, from: .system)
    }

    var isExternalControllerConnected: Bool { external.isConnected }
    var externalControllerName: String? { external.controllerName }
}
