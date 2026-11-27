//
//  RootViewModel.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import Observation

/// Production view model of ``RootView``: holds the app's ``AppDependencies``.
@Observable
final class RootViewModel: RootViewModelType {
    // MARK: - Properties(public)

    /// Factories for every service the onboarding needs.
    let dependencies: AppDependencies

    // MARK: - Init

    /// Creates the root view model.
    ///
    /// - Parameter dependencies: The services to use: ``AppDependencies/live`` in the app, a stubbed
    ///   set in tests and previews.
    init(dependencies: AppDependencies = .live) {
        self.dependencies = dependencies
    }
}
