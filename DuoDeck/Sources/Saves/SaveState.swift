//
//  SaveState.swift
//  DuoDeck
//

import Foundation

/// One saved moment: the core's bytes, a thumbnail, and enough context for the
/// player to recognise it in a list.
///
/// The screenshot is the whole point of the feature's design. "Slot 3" tells
/// you nothing a week later; a picture of where you were tells you everything.
struct SaveState: Identifiable, Codable, Hashable {
    var id: UUID
    var gameID: UUID
    var createdAt: Date

    /// Optional player-written note, e.g. "before the boss".
    var label: String?

    /// Files inside the game's save directory.
    var dataFilename: String
    var screenshotFilename: String?

    /// True for the slot DuoDeck writes automatically on exit, which Quick
    /// Resume reads. Kept distinct so it never crowds out manual saves.
    var isAutosave: Bool = false

    init(id: UUID = UUID(),
         gameID: UUID,
         createdAt: Date = .now,
         label: String? = nil,
         dataFilename: String,
         screenshotFilename: String? = nil,
         isAutosave: Bool = false) {
        self.id = id
        self.gameID = gameID
        self.createdAt = createdAt
        self.label = label
        self.dataFilename = dataFilename
        self.screenshotFilename = screenshotFilename
        self.isAutosave = isAutosave
    }

    var displayTitle: String {
        if let label, !label.isEmpty { return label }
        return isAutosave ? "Quick Resume" : "Save State"
    }

    var timeDescription: String {
        let formatter = DateFormatter()
        if Calendar.current.isDateInToday(createdAt) {
            formatter.dateFormat = "h:mm a"
        } else if Calendar.current.isDateInYesterday(createdAt) {
            return "Yesterday"
        } else {
            formatter.dateFormat = "MMM d"
        }
        return formatter.string(from: createdAt)
    }
}
