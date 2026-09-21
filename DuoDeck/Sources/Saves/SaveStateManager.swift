//
//  SaveStateManager.swift
//  DuoDeck
//
//  Reads and writes save states on disk.
//
//  Layout:
//    Application Support/DuoDeck/SaveStates/<gameID>/
//        index.json          <- [SaveState]
//        <stateID>.state     <- opaque core bytes
//        <stateID>.png       <- thumbnail
//
//  Core bytes are opaque on purpose. DuoDeck never inspects them; only the
//  core that wrote them can read them back, and `restoreState` is expected to
//  throw if handed something it does not recognise.
//

import Foundation
import Observation

@Observable
@MainActor
final class SaveStateManager {

    static let shared = SaveStateManager()

    /// Manual states per game, newest first. Autosaves are excluded — they are
    /// reached through Quick Resume, not the save list.
    private(set) var statesByGame: [UUID: [SaveState]] = [:]

    /// Most save files are a few hundred KB, but nothing stops a core from
    /// writing more. Beyond this many manual states, the oldest is dropped so
    /// the library cannot silently fill the device.
    private let maximumManualStates = 20

    private init() {}

    // MARK: Reading

    func states(for game: Game) -> [SaveState] {
        if let cached = statesByGame[game.id] { return cached }
        let loaded = readIndex(gameID: game.id)
        statesByGame[game.id] = loaded
        return loaded
    }

    func manualStates(for game: Game) -> [SaveState] {
        states(for: game)
            .filter { !$0.isAutosave }
            .sorted { $0.createdAt > $1.createdAt }
    }

    func autosave(for game: Game) -> SaveState? {
        states(for: game).first { $0.isAutosave }
    }

    func data(for state: SaveState) throws -> Data {
        try Data(contentsOf: directory(for: state.gameID)
            .appendingPathComponent(state.dataFilename))
    }

    func screenshotURL(for state: SaveState) -> URL? {
        guard let filename = state.screenshotFilename else { return nil }
        let url = directory(for: state.gameID).appendingPathComponent(filename)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    // MARK: Writing

    @discardableResult
    func save(core: any GameCore,
              for game: Game,
              label: String? = nil,
              isAutosave: Bool = false) throws -> SaveState {

        let payload = try core.serializeState()
        let screenshot = core.captureScreenshot()

        let directory = directory(for: game.id)
        try FileManager.default.createDirectory(at: directory,
                                                withIntermediateDirectories: true)

        let id = UUID()
        let dataFilename = "\(id.uuidString).state"
        try payload.write(to: directory.appendingPathComponent(dataFilename),
                          options: .atomic)

        var screenshotFilename: String?
        if let screenshot {
            let name = "\(id.uuidString).png"
            try? screenshot.write(to: directory.appendingPathComponent(name),
                                  options: .atomic)
            screenshotFilename = name
        }

        let state = SaveState(
            id: id,
            gameID: game.id,
            label: label,
            dataFilename: dataFilename,
            screenshotFilename: screenshotFilename,
            isAutosave: isAutosave
        )

        var all = states(for: game)

        // Only one autosave per game; the new one replaces the old.
        if isAutosave {
            let stale = all.filter(\.isAutosave)
            all.removeAll(where: \.isAutosave)
            stale.forEach { deleteFiles(for: $0) }
        }

        all.append(state)

        // Trim oldest manual states past the cap.
        let manual = all.filter { !$0.isAutosave }.sorted { $0.createdAt > $1.createdAt }
        if manual.count > maximumManualStates {
            for expired in manual.dropFirst(maximumManualStates) {
                all.removeAll { $0.id == expired.id }
                deleteFiles(for: expired)
            }
        }

        statesByGame[game.id] = all
        writeIndex(all, gameID: game.id)
        return state
    }

    func load(_ state: SaveState, into core: any GameCore) throws {
        let payload = try data(for: state)
        try core.restoreState(from: payload)
    }

    // MARK: Deleting

    func delete(_ state: SaveState) {
        var all = statesByGame[state.gameID] ?? readIndex(gameID: state.gameID)
        all.removeAll { $0.id == state.id }
        deleteFiles(for: state)
        statesByGame[state.gameID] = all
        writeIndex(all, gameID: state.gameID)
    }

    func deleteAllStates(for game: Game) {
        try? FileManager.default.removeItem(at: directory(for: game.id))
        statesByGame[game.id] = nil
    }

    // MARK: Private

    private static var root: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask)[0]
        return base
            .appendingPathComponent("DuoDeck", isDirectory: true)
            .appendingPathComponent("SaveStates", isDirectory: true)
    }

    private func directory(for gameID: UUID) -> URL {
        Self.root.appendingPathComponent(gameID.uuidString, isDirectory: true)
    }

    private func indexURL(for gameID: UUID) -> URL {
        directory(for: gameID).appendingPathComponent("index.json")
    }

    private func readIndex(gameID: UUID) -> [SaveState] {
        guard let data = try? Data(contentsOf: indexURL(for: gameID)) else { return [] }
        return (try? JSONDecoder().decode([SaveState].self, from: data)) ?? []
    }

    private func writeIndex(_ states: [SaveState], gameID: UUID) {
        do {
            try FileManager.default.createDirectory(at: directory(for: gameID),
                                                    withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(states)
            try data.write(to: indexURL(for: gameID), options: .atomic)
        } catch {
            print("DuoDeck: failed to write save index — \(error)")
        }
    }

    private func deleteFiles(for state: SaveState) {
        let directory = directory(for: state.gameID)
        try? FileManager.default.removeItem(
            at: directory.appendingPathComponent(state.dataFilename))
        if let screenshot = state.screenshotFilename {
            try? FileManager.default.removeItem(
                at: directory.appendingPathComponent(screenshot))
        }
    }
}
