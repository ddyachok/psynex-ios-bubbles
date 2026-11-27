//
//  RootView.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import SwiftUI

/// Top of the view hierarchy: starts the onboarding flow with the app's dependencies.
///
/// Generic over ``RootViewModelType``, so a preview can inject a fake graph without type erasure.
struct RootView<ViewModel: RootViewModelType>: View {
    // MARK: - Properties

    /// Kept in `@State`, so the view model survives when SwiftUI re-creates this view.
    @State private var viewModel: ViewModel

    /// The onboarding coordinator view, built from the view model's dependencies.
    var body: some View {
        OnboardingCoordinatorView(
            coordinator: OnboardingCoordinator(
                dependencies: viewModel.dependencies
            )
        )
    }

    // MARK: - Init

    /// Creates the root view.
    ///
    /// - Parameter viewModel: An autoclosure forwarded to `State`, which evaluates it only when the
    ///   state is first created, so re-creating the view does not rebuild the view model.
    init(viewModel: @autoclosure @escaping () -> ViewModel) {
        _viewModel = State(wrappedValue: viewModel())
    }
}

#Preview {
    RootView(viewModel: RootViewModel())
}
