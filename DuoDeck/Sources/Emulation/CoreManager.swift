//
//  CoreManager.swift
//  DuoDeck
//
//  Picks a core for a game, owns the running one, and is the only object the
//  player UI talks to.
//

import Foundation
import Observation

/// A game file on disk, plus enough identity to find its saves again.
struct ROMReference: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var system: GameSystem
    /// nil for built-in games like Pong, which have no file.
    var fileURL: URL?

    init(id: UUID = UUID(), system: GameSystem, fileURL: URL? = nil) {
        self.id = id
        self.system = system
        self.fileURL = fileURL
    }
}

/// Factory signature for a core. Registering a type rather than an instance
/// means cores are created per-launch and torn down cleanly.
@MainActor
struct CoreRegistration {
    let system: GameSystem
    let displayName: String
    let fileExtensions: [String]
    let make: () -> any GameCore
}

@Observable
@MainActor
final class CoreManager {

    private(set) var registrations: [CoreRegistration] = []
    private(set) var activeCore: (any GameCore)?
    private(set) var activeGame: Game?

    init() {
        register(
            CoreRegistration(
                system: .duodeck,
                displayName: "DuoDeck Native",
                fileExtensions: [],
                make: { PongCore() }
            )
        )
        // Emulator cores register here as they are added. The rest of the app
        // does not change when they are.
    }

    func register(_ registration: CoreRegistration) {
        registrations.removeAll { $0.system == registration.system }
        registrations.append(registration)
    }

    /// True when DuoDeck can actually run this system. The library greys out
    /// anything that cannot run rather than failing at launch time.
    func canPlay(_ system: GameSystem) -> Bool {
        registrations.contains { $0.system == system }
    }

    /// Systems DuoDeck knows about but has no core for yet. Shown honestly in
    /// Settings instead of pretending the list is complete.
    var systemsWithoutCores: [GameSystem] {
        GameSystem.allCases.filter { !canPlay($0) }
    }

    @discardableResult
    func launch(_ game: Game) throws -> any GameCore {
        stop()

        guard let registration = registrations.first(where: { $0.system == game.system }) else {
            throw GameCoreError.unsupportedROM(game.system.displayName)
        }

        let core = registration.make()
        try core.load(rom: game.romReference)
        core.start()

        activeCore = core
        activeGame = game
        return core
    }

    func stop() {
        activeCore?.stop()
        activeCore = nil
        activeGame = nil
    }
}
