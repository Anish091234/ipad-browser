//
//  SettingsView.swift
//  DuoDeck
//

import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        @Bindable var settings = app.settings

        Form {
            Section("Appearance") {
                NavigationLink {
                    ThemePickerView()
                } label: {
                    LabeledContent("Console Theme", value: app.theme.name)
                }
            }

            Section {
                Picker("Haptic Strength", selection: $settings.hapticStrength) {
                    ForEach(HapticStrength.allCases) { strength in
                        Text(strength.displayName).tag(strength)
                    }
                }
                .onChange(of: settings.hapticStrength) { _, newValue in
                    app.haptics.strength = newValue
                    // Play the new strength immediately. Choosing a haptic
                    // setting without feeling it is guesswork.
                    if newValue != .off { app.haptics.play(.impact) }
                }

                Toggle("Swap A/B and X/Y", isOn: $settings.swapFaceButtons)
            } header: {
                Text("Controls")
            } footer: {
                Text("Swap if your muscle memory comes from a PlayStation or Xbox pad rather than a Nintendo one.")
            }

            Section {
                Toggle("Pause When Folded Shut", isOn: $settings.pauseOnClose)
                Toggle("Quick Resume", isOn: $settings.quickResume)
            } header: {
                Text("iPhone Duo")
            } footer: {
                Text(app.hinge.hasHinge
                     ? "Quick Resume saves your place automatically when you leave a game."
                     : "These apply on iPhone Duo. This device doesn't have a hinge, so folding options have no effect here.")
            }

            Section {
                Toggle("DS Touch Panel on Lower Screen", isOn: $settings.dsTouchPanelMode)
            } header: {
                Text("Dual-Screen Games")
            } footer: {
                Text("On, the lower half becomes the touch panel and the controls shrink around it. Off, the controls stay full size and the touch panel sits above them.")
            }

            Section {
                ForEach(GameSystem.allCases, id: \.self) { system in
                    HStack {
                        Text(system.displayName)
                        Spacer()
                        if app.cores.canPlay(system) {
                            Label("Ready", systemImage: "checkmark.circle.fill")
                                .labelStyle(.iconOnly)
                                .foregroundStyle(.green)
                        } else {
                            Text("No core")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("Systems")
            } footer: {
                // Saying this plainly beats letting someone import a GBA ROM
                // and discover at launch that nothing runs it.
                Text("DuoDeck ships with its own native games. Emulator cores are added separately; systems marked “No core” can be imported but not yet played.")
            }

            Section {
                LabeledContent("Games", value: "\(app.library.games.count)")
                if let name = app.inputs.externalControllerName {
                    LabeledContent("Controller", value: name)
                }
            } header: {
                Text("Library")
            } footer: {
                Text("DuoDeck includes no games or BIOS files. Everything in your library is something you added yourself, and you're responsible for having the right to use it.")
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ThemePickerView: View {
    @Environment(AppState.self) private var app

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 16)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(Theme.all) { theme in
                    Button {
                        app.settings.themeID = theme.id
                    } label: {
                        ThemeSwatch(theme: theme,
                                    isSelected: theme.id == app.settings.themeID)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
        }
        .navigationTitle("Console Theme")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A live miniature of the console body with real buttons on it. A flat colour
/// chip would not tell you what the theme actually looks like in the hand.
private struct ThemeSwatch: View {
    let theme: Theme
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 16).fill(theme.bodyGradient)

                HStack(spacing: 18) {
                    Circle()
                        .fill(theme.buttonFace.color)
                        .frame(width: 26, height: 26)
                    VStack(spacing: 5) {
                        Circle().fill(theme.buttonFace.color).frame(width: 15, height: 15)
                        HStack(spacing: 5) {
                            Circle().fill(theme.buttonFace.color).frame(width: 15, height: 15)
                            Circle().fill(theme.accent.color).frame(width: 15, height: 15)
                        }
                    }
                }
            }
            .frame(height: 92)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(isSelected ? theme.accent.color : .clear, lineWidth: 3)
            )

            HStack(spacing: 4) {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.accent.color)
                }
                Text(theme.name)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
            }
        }
    }
}
