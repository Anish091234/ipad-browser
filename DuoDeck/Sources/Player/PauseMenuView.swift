//
//  PauseMenuView.swift
//  DuoDeck
//
//  The in-game menu, reached by swiping down from the hinge.
//
//  Save states are shown as pictures, not slot numbers. A week later
//  "Slot 3" means nothing and a screenshot of World 3-2 means everything —
//  that is the entire design argument for this screen.
//

import SwiftUI
import UIKit

struct PauseMenuView: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    let game: Game
    let core: any GameCore
    let saves: SaveStateManager

    var onResume: () -> Void
    var onReset: () -> Void
    var onEditLayout: () -> Void
    var onExit: () -> Void
    var onScreenshot: () -> Void

    @State private var speed: Double
    @State private var errorMessage: String?

    init(game: Game,
         core: any GameCore,
         saves: SaveStateManager,
         onResume: @escaping () -> Void,
         onReset: @escaping () -> Void,
         onEditLayout: @escaping () -> Void,
         onExit: @escaping () -> Void,
         onScreenshot: @escaping () -> Void) {
        self.game = game
        self.core = core
        self.saves = saves
        self.onResume = onResume
        self.onReset = onReset
        self.onEditLayout = onEditLayout
        self.onExit = onExit
        self.onScreenshot = onScreenshot
        _speed = State(initialValue: core.speedMultiplier)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    row("Resume", systemImage: "play.fill") {
                        onResume()
                        dismiss()
                    }
                    row("Reset Game", systemImage: "arrow.counterclockwise") {
                        onReset()
                        dismiss()
                    }
                }

                saveStatesSection

                Section {
                    row("Save State", systemImage: "square.and.arrow.down", action: saveState)
                    row("Screenshot", systemImage: "camera", action: onScreenshot)
                    row("Controller Layout", systemImage: "slider.horizontal.3") {
                        dismiss()
                        onEditLayout()
                    }
                }

                Section("Fast Forward") {
                    Picker("Speed", selection: $speed) {
                        Text("1×").tag(1.0)
                        Text("2×").tag(2.0)
                        Text("4×").tag(4.0)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: speed) { _, newValue in
                        core.speedMultiplier = newValue
                    }
                }

                Section {
                    Button(role: .destructive) {
                        onExit()
                        dismiss()
                    } label: {
                        Label("Exit Game", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                } footer: {
                    Text("DuoDeck saves your place automatically when you exit.")
                }
            }
            .navigationTitle(game.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        onResume()
                        dismiss()
                    }
                }
            }
            .alert("Couldn't do that",
                   isPresented: Binding(get: { errorMessage != nil },
                                        set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    @ViewBuilder
    private var saveStatesSection: some View {
        let states = saves.manualStates(for: game)
        if !states.isEmpty {
            Section("Save States") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(states) { state in
                            Button {
                                loadState(state)
                            } label: {
                                SaveStateThumbnail(state: state, saves: saves)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: .destructive) {
                                    saves.delete(state)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private func row(_ title: String,
                     systemImage: String,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
        }
    }

    private func saveState() {
        do {
            try saves.save(core: core, for: game)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadState(_ state: SaveState) {
        do {
            try saves.load(state, into: core)
            onResume()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// A save state as the player recognises it: the picture first, the time
/// second, the ID never.
struct SaveStateThumbnail: View {
    @Environment(\.theme) private var theme
    let state: SaveState
    let saves: SaveStateManager

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.black)

                if let url = saves.screenshotURL(for: state),
                   let data = try? Data(contentsOf: url),
                   let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .interpolation(.none)
                        .aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: "photo")
                        .foregroundStyle(.white.opacity(0.3))
                }
            }
            .frame(width: 112, height: 84)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(state.isAutosave ? theme.accent.color : .clear, lineWidth: 2)
            )

            Text(state.displayTitle)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .lineLimit(1)
            Text(state.timeDescription)
                .font(.system(size: 10, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .frame(width: 112)
    }
}
