//
//  BubblesViewModelType.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import Foundation

/// What the bubble scene views read and call, so they can run against a preview or test double.
///
/// ``BubblesViewModel`` is the production implementation.
protocol BubblesViewModelType: Observable, AnyObject {
    // MARK: - Properties(public)

    /// The current step of the scene.
    var phase: BubblesPhase { get }
    /// The snapshot the Canvas layers draw this frame.
    var frame: BubbleFrame { get }
    /// The scene layout, or `nil` before the view tree has been measured.
    var layout: SceneLayout? { get }
    /// Portraits and the film texture, or `nil` while loading.
    var assets: SceneAssets? { get }
    /// The current quality tier; lower tiers draw fewer bubbles and simpler film.
    var qualityTier: QualityTier { get }
    /// Whether the scene runs or shows one still bubble.
    var mode: PresentationMode { get }
    /// Matte rings and a solid canvas instead of the film and the colour field.
    var isMatte: Bool { get }
    /// Whether the drag hint is shown.
    var isHintVisible: Bool { get }

    /// Changes each time the seed enters, so the opening can play again.
    var introID: Int { get }

    /// Performance statistics for the HUD, or `nil` while it is hidden.
    var readout: PerformanceReadout? { get }
    /// The device's thermal state and Low Power Mode, before reviewer overrides.
    var systemConditions: DeviceConditions { get }
    /// The system accessibility settings, before reviewer overrides.
    var accessibility: AccessibilitySettings { get }
    /// Reviewer panel switches; the panel writes them directly.
    var overrides: ReviewerOverrides { get set }
    /// Index into `Person.catalog` for each bubble, shuffled per run.
    var portraitOrder: [Int] { get }

    // MARK: - Methods(public)

    /// The screen appeared: start the frame loop and services.
    func onAppear()
    /// The screen went away: stop everything.
    func onDisappear()
    /// The measured layout changed.
    func layoutChanged(_ layout: SceneLayout)
    /// The accessibility settings in the environment changed.
    func accessibilityChanged(_ settings: AccessibilitySettings)
    /// The app moved to or from the foreground.
    func sceneActivityChanged(isActive: Bool)
    /// A finger went down at a point in screen space, in points (pt).
    func touchBegan(at point: CGPoint)
    /// The finger moved; `velocity` in points per second.
    func touchMoved(to point: CGPoint, velocity: CGSize)
    /// The finger lifted; `velocity` in points per second.
    func touchEnded(velocity: CGSize)
    /// The system took over the gesture; treated as a release at rest.
    func touchCancelled()
    /// The last bubble was tapped.
    func didTapStart()
    /// The Skip button was tapped.
    func didTapSkip()
    /// The scene should play again from the seed.
    func didTapReplay()
    /// The reviewer panel button was tapped.
    func didTapReviewerPanel()
}
