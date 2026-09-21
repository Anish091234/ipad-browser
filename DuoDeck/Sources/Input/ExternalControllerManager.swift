//
//  ExternalControllerManager.swift
//  DuoDeck
//
//  MFi / DualSense / Xbox / Switch Pro support via GameController.
//
//  When a physical pad is attached the on-screen controller is not just
//  redundant, it is in the way — so the lower half becomes something useful
//  instead (see ControllerHalfView). That handoff is the reason this manager
//  publishes `isConnected` rather than each view asking GCController directly.
//

import Foundation
import GameController
import Observation

@Observable
@MainActor
final class ExternalControllerManager {

    private(set) var isConnected: Bool = false
    /// e.g. "DualSense Wireless Controller". Shown in the HUD on connect.
    private(set) var controllerName: String?

    /// Called with (input, pressed) whenever a physical control changes.
    /// InputManager assigns this; nothing else should.
    var handler: ((GameInput, Bool) -> Void)?

    // nonisolated so `deinit` can tear these down; under strict
    // concurrency a deinit may not touch MainActor-isolated state.
    private nonisolated(unsafe) var observers: [NSObjectProtocol] = []
    /// Last known state per input, so we only forward genuine transitions.
    /// GameController fires handlers on analog jitter too, and passing that
    /// straight through would spam the core with duplicate presses.
    private var lastState: [GameInput: Bool] = [:]

    init() {
        let center = NotificationCenter.default

        observers.append(center.addObserver(
            forName: .GCControllerDidConnect, object: nil, queue: .main
        ) { [weak self] note in
            MainActor.assumeIsolated {
                guard let controller = note.object as? GCController else { return }
                self?.attach(controller)
            }
        })

        observers.append(center.addObserver(
            forName: .GCControllerDidDisconnect, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshConnectionState()
            }
        })

        // A pad may already be paired before the app launched.
        GCController.controllers().forEach { attach($0) }
        refreshConnectionState()

        GCController.startWirelessControllerDiscovery()
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
        GCController.stopWirelessControllerDiscovery()
    }

    private func refreshConnectionState() {
        let controllers = GCController.controllers()
        isConnected = !controllers.isEmpty
        controllerName = controllers.first?.vendorName
        if !isConnected {
            // Release everything: a pad yanked mid-press must not leave a
            // direction stuck down in the core.
            for (input, wasPressed) in lastState where wasPressed {
                handler?(input, false)
            }
            lastState.removeAll()
        }
    }

    private func attach(_ controller: GCController) {
        guard let pad = controller.extendedGamepad else { return }

        pad.valueChangedHandler = { [weak self] pad, _ in
            MainActor.assumeIsolated {
                self?.forward(pad)
            }
        }

        isConnected = true
        controllerName = controller.vendorName
    }

    private func forward(_ pad: GCExtendedGamepad) {
        // The d-pad and the left stick both drive the same four directions.
        // Games from this era have no analogue movement, so the stick is
        // thresholded rather than passed through.
        let stick = pad.leftThumbstick
        let threshold: Float = 0.5

        send(.up,    pad.dpad.up.isPressed    || stick.yAxis.value >  threshold)
        send(.down,  pad.dpad.down.isPressed  || stick.yAxis.value < -threshold)
        send(.left,  pad.dpad.left.isPressed  || stick.xAxis.value < -threshold)
        send(.right, pad.dpad.right.isPressed || stick.xAxis.value >  threshold)

        // Note the mapping: a DualSense cross sits where a Nintendo B sits.
        // DuoDeck maps by *position*, not by letter, because muscle memory is
        // positional. Settings offers a swap for players who disagree.
        send(.a, pad.buttonA.isPressed)
        send(.b, pad.buttonB.isPressed)
        send(.x, pad.buttonX.isPressed)
        send(.y, pad.buttonY.isPressed)

        send(.l,  pad.leftShoulder.isPressed)
        send(.r,  pad.rightShoulder.isPressed)
        send(.l2, pad.leftTrigger.isPressed)
        send(.r2, pad.rightTrigger.isPressed)

        send(.start,  pad.buttonMenu.isPressed)
        send(.select, pad.buttonOptions?.isPressed ?? false)
    }

    private func send(_ input: GameInput, _ pressed: Bool) {
        guard lastState[input] != pressed else { return }
        lastState[input] = pressed
        handler?(input, pressed)
    }
}
