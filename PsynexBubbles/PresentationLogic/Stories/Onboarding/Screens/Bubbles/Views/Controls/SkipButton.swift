//
//  SkipButton.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import SwiftUI

/// The glass Skip button in the top trailing corner; leaves the scene at any phase.
struct SkipButton: View {
    // MARK: - Properties

    /// Called on tap.
    let action: EmptyAction

    var body: some View {
        Button(action: action) {
            Text(.onboardingSkip)
                .font(.headline)
                .frame(minHeight: Spacing.controlLabelHeight)
        }
        .buttonStyle(.glass)
    }
}
