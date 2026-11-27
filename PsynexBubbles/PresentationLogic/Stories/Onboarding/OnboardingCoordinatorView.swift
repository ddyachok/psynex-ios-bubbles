//
//  OnboardingCoordinatorView.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import SwiftUI

/// The root of the onboarding flow: renders the ``OnboardingCoordinator``'s screen and sheet.
///
/// Screens cross-fade with ``MotionTokens/screenChange``.
struct OnboardingCoordinatorView: View {
    // MARK: - Properties

    /// Held in `@State` so the coordinator survives parent re-renders.
    @State private var coordinator: OnboardingCoordinator

    var body: some View {
        ZStack {
            switch coordinator.screen {
            case .bubbles:
                BubblesScreen(viewModel: coordinator.bubblesViewModel())
                    .transition(.opacity)

            case .finished:
                FinishedView(onReplay: coordinator.replay)
                    .transition(.opacity)
            }
        }
        .animation(MotionTokens.screenChange, value: coordinator.screen)
        .sheet(item: $coordinator.sheet) { sheet in
            switch sheet {
            case .reviewerPanel:
                ReviewerPanelView(viewModel: coordinator.bubblesViewModel())
            }
        }
    }

    // MARK: - Init

    /// Creates the view; the autoclosure builds the coordinator only once, on first render.
    init(coordinator: @autoclosure @escaping () -> OnboardingCoordinator) {
        _coordinator = State(wrappedValue: coordinator())
    }
}
