//
//  PsynexBubblesApp.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import SwiftUI

/// App entry point: one window that hosts the onboarding.
///
/// The root view model lives in `@State`, so SwiftUI builds it and its dependency graph once
/// for the life of the scene instead of on every `body` evaluation.
@main
struct PsynexBubblesApp: App {
    // MARK: - Properties(public)

    /// The single window group, showing ``RootView``.
    var body: some Scene {
        WindowGroup {
            RootView(viewModel: rootViewModel)
        }
    }

    // MARK: - Properties(private)

    @State private var rootViewModel = RootViewModel()
}
