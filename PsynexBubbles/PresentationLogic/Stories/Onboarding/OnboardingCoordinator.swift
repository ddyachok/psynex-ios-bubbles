//
//  OnboardingCoordinator.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import Foundation
import Observation

/// Owns onboarding navigation: which screen is shown and whether the reviewer panel sheet is up.
///
/// Screens never navigate themselves. ``BubblesViewModel`` reports start, skip and
/// panel requests through its events, and the coordinator turns them into
/// ``screen`` and ``sheet`` changes that ``OnboardingCoordinatorView`` renders.
@Observable
final class OnboardingCoordinator {
    // MARK: - Nested Types

    /// The full-screen destinations of the onboarding flow.
    enum Screen: Equatable {
        /// The interactive bubble scene.
        case bubbles
        /// The closing screen shown after start or skip, with a replay action.
        case finished
    }

    /// Sheets presented over the current screen.
    enum Sheet: Identifiable {
        /// The reviewer panel with scene tuning controls and the performance HUD.
        case reviewerPanel

        /// The case itself, since each sheet is presented at most once at a time.
        var id: Self {
            self
        }
    }

    // MARK: - Properties(public)

    /// The screen currently shown; only the coordinator changes it.
    private(set) var screen = Screen.bubbles
    /// The sheet currently presented, or `nil`; bound two-way so a swipe-down dismiss clears it.
    var sheet: Sheet?

    // MARK: - Properties(private)

    private let dependencies: AppDependencies

    /// One view model per run of the scene, so the screen and the reviewer sheet share it.
    @ObservationIgnored
    private var currentBubblesViewModel: BubblesViewModel?

    // MARK: - Init

    /// Creates the coordinator with the app-wide dependency container.
    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    // MARK: - Methods(public)

    /// Returns the view model for the current run of the scene, creating it on first use.
    ///
    /// The screen and the reviewer panel both call this, so they read and tune the
    /// same simulation. The instance lives until ``replay()`` discards it.
    func bubblesViewModel() -> BubblesViewModel {
        if let currentBubblesViewModel {
            return currentBubblesViewModel
        }

        let viewModel = BubblesViewModel(
            dependencies: dependencies.makeBubblesDependencies(),
            events: .init(
                onStart: { [weak self] in
                    self?.finish()
                },
                onSkip: { [weak self] in
                    self?.finish()
                },
                onShowReviewerPanel: { [weak self] in
                    self?.sheet = .reviewerPanel
                }
            )
        )
        currentBubblesViewModel = viewModel

        return viewModel
    }

    /// Starts a fresh run of the bubble scene with a new view model.
    func replay() {
        currentBubblesViewModel = nil
        screen = .bubbles
    }

    // MARK: - Methods(private)

    private func finish() {
        sheet = nil
        screen = .finished
    }
}
