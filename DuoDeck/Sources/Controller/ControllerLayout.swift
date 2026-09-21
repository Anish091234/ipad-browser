//
//  ControllerLayout.swift
//  DuoDeck
//
//  Where the controls sit, and how the player rearranges them.
//
//  Positions are normalised 0...1 within the controller half, never points.
//  That is not tidiness — the controller half is a different size folded than
//  unfolded, and on every non-Duo iPhone it is a different size again. A
//  layout stored in points would be wrong on two of those three.
//

import SwiftUI
import Observation

// MARK: - Elements

/// One draggable thing on the controller surface.
enum ControlKind: Codable, Hashable {
    /// The four directions as one physical pad. Never four separate buttons —
    /// see DPadView for why.
    case dpad
    /// A, B, X, Y as one cluster, so the diamond keeps its shape when moved.
    case faceCluster
    case button(GameInput)
    case shoulder(GameInput)

    var displayName: String {
        switch self {
        case .dpad: "D-Pad"
        case .faceCluster: "Face Buttons"
        case .button(let input): input.displayName
        case .shoulder(let input): input.displayName
        }
    }

    /// Inputs this element can produce. Used to hide controls a core does not
    /// read — a Game Boy layout should not show X and Y.
    var inputs: Set<GameInput> {
        switch self {
        case .dpad: [.up, .down, .left, .right]
        case .faceCluster: [.a, .b, .x, .y]
        case .button(let input), .shoulder(let input): [input]
        }
    }
}

struct ControlElement: Identifiable, Codable, Hashable {
    var id: UUID
    var kind: ControlKind
    /// Centre of the element, normalised within the controller half.
    var position: CGPoint
    /// 1.0 is the default size. The editor allows 0.7...1.5.
    var scale: Double

    init(id: UUID = UUID(), kind: ControlKind, position: CGPoint, scale: Double = 1) {
        self.id = id
        self.kind = kind
        self.position = position
        self.scale = scale
    }
}

// MARK: - Layout

struct ControllerLayout: Codable, Hashable {
    var elements: [ControlElement]

    func filtered(to supported: Set<GameInput>) -> ControllerLayout {
        // Keep an element if the core reads anything it produces. A d-pad
        // survives even if a core ignores Up, which is the right call — half a
        // d-pad would look broken.
        ControllerLayout(elements: elements.filter { !$0.kind.inputs.isDisjoint(with: supported) })
    }
}

extension ControllerLayout {

    /// The default arrangement for a system.
    ///
    /// Everything sits in the lower ~70% of the half. The top strip is left
    /// clear because on a folded Duo that strip is nearest the crease, where
    /// the thumb has to reach over the hinge to get to it.
    static func standard(for system: GameSystem) -> ControllerLayout {
        var elements: [ControlElement] = [
            ControlElement(kind: .dpad, position: CGPoint(x: 0.22, y: 0.58)),
            ControlElement(kind: .faceCluster, position: CGPoint(x: 0.78, y: 0.58)),
            ControlElement(kind: .button(.select), position: CGPoint(x: 0.40, y: 0.88)),
            ControlElement(kind: .button(.start), position: CGPoint(x: 0.60, y: 0.88))
        ]

        switch system {
        case .gba, .nds, .snes:
            elements.append(ControlElement(kind: .shoulder(.l), position: CGPoint(x: 0.14, y: 0.14)))
            elements.append(ControlElement(kind: .shoulder(.r), position: CGPoint(x: 0.86, y: 0.14)))
        case .genesis:
            elements.append(ControlElement(kind: .shoulder(.r), position: CGPoint(x: 0.86, y: 0.14)))
        case .gb, .gbc, .nes, .duodeck:
            break
        }

        return ControllerLayout(elements: elements)
    }

    /// DS mode puts the console's own touch panel where the face buttons
    /// would otherwise be, so the controls shrink and hug the edges.
    ///
    /// This is the honest resolution of a real conflict: on a DS the lower
    /// panel *is* the touchscreen, so it cannot also be covered in buttons.
    /// Something has to give, and it is the buttons' size, not the panel.
    static var dsTouchMode: ControllerLayout {
        ControllerLayout(elements: [
            ControlElement(kind: .dpad, position: CGPoint(x: 0.12, y: 0.55), scale: 0.78),
            ControlElement(kind: .faceCluster, position: CGPoint(x: 0.88, y: 0.55), scale: 0.78),
            ControlElement(kind: .shoulder(.l), position: CGPoint(x: 0.10, y: 0.08), scale: 0.8),
            ControlElement(kind: .shoulder(.r), position: CGPoint(x: 0.90, y: 0.08), scale: 0.8),
            ControlElement(kind: .button(.select), position: CGPoint(x: 0.42, y: 0.94), scale: 0.8),
            ControlElement(kind: .button(.start), position: CGPoint(x: 0.58, y: 0.94), scale: 0.8)
        ])
    }
}

// MARK: - Persistence

/// Layouts are stored per system, with an optional per-game override — the
/// granularity the brief asked for. A player who moves the d-pad once wants it
/// moved for every Game Boy game; a player who remaps one awkward game wants
/// only that game changed.
@Observable
@MainActor
final class ControllerLayoutStore {

    private var systemLayouts: [GameSystem: ControllerLayout] = [:]
    private var gameLayouts: [UUID: ControllerLayout] = [:]

    private let defaults = UserDefaults.standard
    private let systemKey = "DuoDeck.controllerLayouts.system"
    private let gameKey = "DuoDeck.controllerLayouts.game"

    init() {
        load()
    }

    func layout(for game: Game, dsTouchMode: Bool = false) -> ControllerLayout {
        if let override = gameLayouts[game.id] { return override }
        if let stored = systemLayouts[game.system] { return stored }
        if dsTouchMode && game.system.isDualScreen { return .dsTouchMode }
        return .standard(for: game.system)
    }

    func hasCustomLayout(for game: Game) -> Bool {
        gameLayouts[game.id] != nil || systemLayouts[game.system] != nil
    }

    func save(_ layout: ControllerLayout, for game: Game, scope: Scope) {
        switch scope {
        case .thisGame:
            gameLayouts[game.id] = layout
        case .allGamesOnSystem:
            systemLayouts[game.system] = layout
            // A system-wide change should actually take effect, so the
            // per-game override that shadowed it is cleared.
            gameLayouts[game.id] = nil
        }
        persist()
    }

    func resetLayout(for game: Game) {
        gameLayouts[game.id] = nil
        systemLayouts[game.system] = nil
        persist()
    }

    enum Scope {
        case thisGame
        case allGamesOnSystem
    }

    // MARK: Private

    private func load() {
        if let data = defaults.data(forKey: systemKey),
           let decoded = try? JSONDecoder().decode([String: ControllerLayout].self, from: data) {
            systemLayouts = decoded.reduce(into: [:]) { result, pair in
                if let system = GameSystem(rawValue: pair.key) {
                    result[system] = pair.value
                }
            }
        }
        if let data = defaults.data(forKey: gameKey),
           let decoded = try? JSONDecoder().decode([UUID: ControllerLayout].self, from: data) {
            gameLayouts = decoded
        }
    }

    private func persist() {
        let systemEncodable = systemLayouts.reduce(into: [String: ControllerLayout]()) {
            $0[$1.key.rawValue] = $1.value
        }
        if let data = try? JSONEncoder().encode(systemEncodable) {
            defaults.set(data, forKey: systemKey)
        }
        if let data = try? JSONEncoder().encode(gameLayouts) {
            defaults.set(data, forKey: gameKey)
        }
    }
}
