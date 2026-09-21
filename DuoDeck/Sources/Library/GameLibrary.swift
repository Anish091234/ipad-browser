//
//  GameLibrary.swift
//  DuoDeck
//
//  The player's collection: what they own, what they've played, how long.
//
//  DuoDeck ships no games and no BIOS files. Everything here arrives by the
//  user importing a file they already have. That is not just a legal posture
//  (App Review 4.7 permits retro emulators but makes the developer
//  responsible for what is offered) — it also keeps this type simple, because
//  there is no catalogue to sync.
//

import Foundation
import Observation
import UniformTypeIdentifiers

// MARK: - Model

struct Game: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var system: GameSystem
    var romReference: ROMReference

    /// Seconds played, accumulated across sessions.
    var playtimeSeconds: TimeInterval = 0
    var lastPlayed: Date?
    var isFavorite: Bool = false
    /// True for games built into the app (Pong), which cannot be deleted.
    var isBuiltIn: Bool = false

    /// Filename of cover art inside the artwork directory, if the user set one.
    var artworkFilename: String?

    init(id: UUID = UUID(),
         title: String,
         system: GameSystem,
         romReference: ROMReference,
         isBuiltIn: Bool = false) {
        self.id = id
        self.title = title
        self.system = system
        self.romReference = romReference
        self.isBuiltIn = isBuiltIn
    }

    var playtimeDescription: String {
        let total = Int(playtimeSeconds)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        if hours > 0 { return "\(hours)h \(minutes)m" }
        if minutes > 0 { return "\(minutes)m" }
        return "Not played"
    }

    var lastPlayedDescription: String {
        guard let lastPlayed else { return "Never" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: lastPlayed, relativeTo: .now)
    }
}

// MARK: - Library

@Observable
@MainActor
final class GameLibrary {

    private(set) var games: [Game] = []

    private let storage = LibraryStorage()

    init() {
        games = storage.load()
        seedBuiltInsIfNeeded()
    }

    // MARK: Derived collections

    /// Recently played, most recent first. Drives the home screen's
    /// "Continue Playing" rail.
    var recentlyPlayed: [Game] {
        games
            .filter { $0.lastPlayed != nil }
            .sorted { ($0.lastPlayed ?? .distantPast) > ($1.lastPlayed ?? .distantPast) }
    }

    var favorites: [Game] {
        games.filter(\.isFavorite).sorted { $0.title < $1.title }
    }

    var mostRecent: Game? { recentlyPlayed.first }

    func games(for system: GameSystem) -> [Game] {
        games.filter { $0.system == system }.sorted { $0.title < $1.title }
    }

    /// Systems the player actually has games for. The library's system filter
    /// only shows these, rather than a wall of empty categories.
    var populatedSystems: [GameSystem] {
        let present = Set(games.map(\.system))
        return GameSystem.allCases.filter { present.contains($0) }
    }

    // MARK: Mutation

    func add(_ game: Game) {
        games.append(game)
        persist()
    }

    func remove(_ game: Game) {
        guard !game.isBuiltIn else { return }
        games.removeAll { $0.id == game.id }
        if let url = game.romReference.fileURL {
            try? FileManager.default.removeItem(at: url)
        }
        SaveStateManager.shared.deleteAllStates(for: game)
        persist()
    }

    func toggleFavorite(_ game: Game) {
        guard let index = games.firstIndex(where: { $0.id == game.id }) else { return }
        games[index].isFavorite.toggle()
        persist()
    }

    /// Called when a play session ends. Playtime is accumulated here rather
    /// than in the player view so a crash mid-session does not lose it — the
    /// player view checkpoints periodically.
    func recordSession(for gameID: UUID, seconds: TimeInterval) {
        guard let index = games.firstIndex(where: { $0.id == gameID }) else { return }
        games[index].playtimeSeconds += max(0, seconds)
        games[index].lastPlayed = .now
        persist()
    }

    // MARK: Importing

    /// File types DuoDeck will accept. Deliberately permissive: the core
    /// decides whether it can actually run the bytes.
    static var importableTypes: [UTType] {
        [.data]
    }

    /// Copies a user-picked file into the app's ROM directory and creates a
    /// library entry.
    ///
    /// Throws rather than silently skipping, because a failed import that
    /// looks like success is the most confusing thing an importer can do.
    @discardableResult
    func importGame(from sourceURL: URL) throws -> Game {
        let needsScope = sourceURL.startAccessingSecurityScopedResource()
        defer { if needsScope { sourceURL.stopAccessingSecurityScopedResource() } }

        let ext = sourceURL.pathExtension.lowercased()
        let system = GameSystem.system(forFileExtension: ext)

        guard let system else {
            throw LibraryError.unrecognisedFormat(ext.isEmpty ? "file" : ".\(ext)")
        }

        let destinationDirectory = LibraryStorage.romsDirectory
        try FileManager.default.createDirectory(at: destinationDirectory,
                                                withIntermediateDirectories: true)

        let destination = destinationDirectory
            .appendingPathComponent("\(UUID().uuidString).\(ext)")
        try FileManager.default.copyItem(at: sourceURL, to: destination)

        let title = sourceURL.deletingPathExtension().lastPathComponent
        let reference = ROMReference(system: system, fileURL: destination)
        let game = Game(title: title, system: system, romReference: reference)
        add(game)
        return game
    }

    // MARK: Private

    private func seedBuiltInsIfNeeded() {
        guard !games.contains(where: { $0.isBuiltIn }) else { return }
        let pong = Game(
            title: "Deck Pong",
            system: .duodeck,
            romReference: ROMReference(system: .duodeck),
            isBuiltIn: true
        )
        games.insert(pong, at: 0)
        persist()
    }

    private func persist() {
        storage.save(games)
    }
}

enum LibraryError: LocalizedError {
    case unrecognisedFormat(String)

    var errorDescription: String? {
        switch self {
        case .unrecognisedFormat(let ext):
            "DuoDeck does not recognise \(ext) as a game file."
        }
    }
}

// MARK: - File extension mapping

extension GameSystem {
    static func system(forFileExtension ext: String) -> GameSystem? {
        switch ext.lowercased() {
        case "gb": .gb
        case "gbc": .gbc
        case "gba": .gba
        case "nds": .nds
        case "nes": .nes
        case "smc", "sfc": .snes
        case "md", "gen", "bin": .genesis
        default: nil
        }
    }
}

// MARK: - Persistence

/// JSON on disk. Small, inspectable, and trivially migrated — the library is
/// a few hundred entries at most, so a database would be overkill.
private struct LibraryStorage {

    static var supportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask)[0]
        return base.appendingPathComponent("DuoDeck", isDirectory: true)
    }

    static var romsDirectory: URL {
        supportDirectory.appendingPathComponent("ROMs", isDirectory: true)
    }

    private var fileURL: URL {
        Self.supportDirectory.appendingPathComponent("library.json")
    }

    func load() -> [Game] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return (try? JSONDecoder().decode([Game].self, from: data)) ?? []
    }

    func save(_ games: [Game]) {
        do {
            try FileManager.default.createDirectory(at: Self.supportDirectory,
                                                    withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(games)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // A failed write is worth knowing about in the console but must
            // not take the app down mid-session.
            print("DuoDeck: failed to persist library — \(error)")
        }
    }
}
