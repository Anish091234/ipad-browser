//
//  LibraryView.swift
//  DuoDeck
//
//  The home screen: what you were playing, and everything you own.
//
//  Deliberately not a file browser. A ROM list sorted by filename is what an
//  emulator looks like; a shelf with cover art, playtime and a Continue button
//  is what a console looks like, and the difference is most of why someone
//  would choose this app.
//

import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @Environment(AppState.self) private var app

    @State private var isImporting = false
    @State private var importError: String?
    @State private var systemFilter: GameSystem?
    @State private var searchText = ""

    private let columns = [GridItem(.adaptive(minimum: 116), spacing: 16)]

    var body: some View {
        @Bindable var app = app

        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 26) {
                    if let recent = app.library.mostRecent, searchText.isEmpty {
                        section("Continue Playing") {
                            ContinueCard(game: recent) { play(recent) }
                        }
                    }

                    if !app.library.favorites.isEmpty && searchText.isEmpty {
                        section("Favorites") {
                            gameRow(app.library.favorites)
                        }
                    }

                    section("Your Games") {
                        systemFilterBar

                        if filteredGames.isEmpty {
                            EmptyLibraryView(isImporting: $isImporting)
                                .padding(.top, 8)
                        } else {
                            LazyVGrid(columns: columns, spacing: 18) {
                                ForEach(filteredGames) { game in
                                    GameCard(game: game) { play(game) }
                                        .contextMenu { contextMenu(for: game) }
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("DuoDeck")
            .searchable(text: $searchText, prompt: "Search games")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { isImporting = true } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Import a game")
                }
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .fileImporter(
                isPresented: $isImporting,
                allowedContentTypes: GameLibrary.importableTypes,
                allowsMultipleSelection: true
            ) { result in
                handleImport(result)
            }
            .alert("Import failed",
                   isPresented: Binding(get: { importError != nil },
                                        set: { if !$0 { importError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(importError ?? "")
            }
            .fullScreenCover(item: $app.activeGame) { game in
                PlayerView(game: game)
                    .environment(app)
            }
        }
    }

    // MARK: Pieces

    private func section<Content: View>(_ title: String,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
            content()
        }
    }

    private func gameRow(_ games: [Game]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(games) { game in
                    GameCard(game: game) { play(game) }
                        .frame(width: 116)
                }
            }
        }
    }

    @ViewBuilder
    private var systemFilterBar: some View {
        let systems = app.library.populatedSystems
        if systems.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    filterChip(title: "All", isOn: systemFilter == nil) {
                        systemFilter = nil
                    }
                    ForEach(systems, id: \.self) { system in
                        filterChip(title: system.shortName,
                                   isOn: systemFilter == system) {
                            systemFilter = systemFilter == system ? nil : system
                        }
                    }
                }
            }
        }
    }

    private func filterChip(title: String,
                            isOn: Bool,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    Capsule().fill(isOn ? app.theme.accent.color : Color.secondary.opacity(0.15))
                )
                .foregroundStyle(isOn ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func contextMenu(for game: Game) -> some View {
        Button {
            app.library.toggleFavorite(game)
        } label: {
            Label(game.isFavorite ? "Remove from Favorites" : "Add to Favorites",
                  systemImage: game.isFavorite ? "star.slash" : "star")
        }

        if !game.isBuiltIn {
            Button(role: .destructive) {
                app.library.remove(game)
            } label: {
                Label("Delete Game", systemImage: "trash")
            }
        }
    }

    // MARK: Data

    private var filteredGames: [Game] {
        var games = app.library.games

        if let systemFilter {
            games = games.filter { $0.system == systemFilter }
        }
        if !searchText.isEmpty {
            games = games.filter {
                $0.title.localizedCaseInsensitiveContains(searchText)
            }
        }
        return games.sorted { $0.title < $1.title }
    }

    // MARK: Actions

    private func play(_ game: Game) {
        guard app.cores.canPlay(game.system) else {
            importError = """
            DuoDeck doesn't have a core for \(game.system.displayName) yet, \
            so this game can't run.
            """
            return
        }
        app.activeGame = game
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            // Import every file that can be imported, then report the ones
            // that could not — a single bad file must not abandon the batch.
            var failures: [String] = []
            for url in urls {
                do {
                    try app.library.importGame(from: url)
                } catch {
                    failures.append("\(url.lastPathComponent): \(error.localizedDescription)")
                }
            }
            if !failures.isEmpty {
                importError = failures.joined(separator: "\n")
            }
        case .failure(let error):
            importError = error.localizedDescription
        }
    }
}

private struct EmptyLibraryView: View {
    @Binding var isImporting: Bool

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "tray")
                .font(.system(size: 30))
                .foregroundStyle(.secondary)
            Text("No games yet")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
            Text("Import a homebrew game or a file you own to get started.")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Import Game") { isImporting = true }
                .buttonStyle(.borderedProminent)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
    }
}
