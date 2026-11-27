//
//  FinishedView.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import SwiftUI

/// End of the test scenario: the brief asks for no further screens.
struct FinishedView: View {
    // MARK: - Properties

    /// Starts the bubble scene again.
    let onReplay: EmptyAction

    var body: some View {
        Button(action: onReplay) {
            Label(.onboardingReplay, symbol: .replay)
                .font(.headline)
                .frame(minHeight: Spacing.controlLabelHeight)
        }
        .buttonStyle(.glass)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.canvas))
    }
}

#Preview {
    FinishedView(onReplay: {})
}
