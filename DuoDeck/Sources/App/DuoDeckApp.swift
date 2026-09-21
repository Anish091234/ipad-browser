//
//  DuoDeckApp.swift
//  DuoDeck
//

import SwiftUI

@main
struct DuoDeckApp: App {

    @State private var app = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .environment(\.theme, app.theme)
                // Hinge tracking is installed once, at the root, so the state
                // survives navigation. `onHingeChange` reports changes only —
                // a view that attaches it late can sit at a stale value until
                // the next fold.
                .tracksHinge(app.hinge)
        }
    }
}

struct RootView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        LibraryView()
            .environment(\.theme, app.theme)
            .tint(app.theme.accent.color)
    }
}
