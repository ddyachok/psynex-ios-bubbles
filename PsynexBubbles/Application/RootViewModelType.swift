//
//  RootViewModelType.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import Observation

/// What ``RootView`` needs from its view model.
///
/// A protocol, so previews and tests can supply their own dependency graph.
protocol RootViewModelType: Observable {
    /// The composition root the onboarding flow builds its services from.
    var dependencies: AppDependencies { get }
}
