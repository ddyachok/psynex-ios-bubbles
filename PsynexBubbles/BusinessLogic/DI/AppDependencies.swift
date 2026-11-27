//
//  AppDependencies.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// Composition root. The brief bans package macros, so dependencies are passed by hand.
///
/// Each member is a factory, not an instance: every call builds a fresh service, and a test or a
/// preview can replace one factory without touching the others.
struct AppDependencies {
    /// The production graph: Core Motion, the display link, bundled portraits, real haptics and
    /// audio, and the system thermal and power state.
    static let live = Self(
        makeMotionService: {
            MotionService()
        },
        makeFrameDriver: {
            DisplayLinkDriver()
        },
        makeAssetsLoader: {
            SceneAssetsLoader(
                repository: PortraitRepository(
                    tints: [.psynexAqua, .psynexBlue, .psynexViolet, .psynexMagenta, .psynexTangerine],
                    markTint: .psynexBlue
                )
            )
        },
        makeFeedback: {
            FeedbackEngine()
        },
        makeDeviceConditions: {
            DeviceConditionsService()
        }
    )
    
    /// Builds the gravity source for tilt.
    var makeMotionService: () -> any MotionServiceProtocol
    /// Builds the per-frame clock that drives the simulation.
    var makeFrameDriver: () -> any FrameDriving
    /// Builds the loader that prepares portraits and other scene assets off the main actor.
    var makeAssetsLoader: () -> any SceneAssetsLoaderType
    /// Builds the sound and haptics service.
    var makeFeedback: () -> any FeedbackServiceProtocol
    /// Builds the stream of thermal state and Low Power Mode.
    var makeDeviceConditions: () -> any DeviceConditionsServiceProtocol
    
    /// Bundles one fresh instance of every service the bubbles screen needs.
    ///
    /// - Returns: The dependencies of ``BubblesViewModel``.
    func makeBubblesDependencies() -> BubblesViewModel.Dependencies {
        BubblesViewModel.Dependencies(
            motion: makeMotionService(),
            frameDriver: makeFrameDriver(),
            assetsLoader: makeAssetsLoader(),
            feedback: makeFeedback(),
            deviceConditions: makeDeviceConditions()
        )
    }
}
