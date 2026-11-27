//
//  BubblesViewModel.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import CoreGraphics
import Observation
import os
import simd

/// Runs the bubble scene: owns the physics simulation, turns touches into actions
/// and drives the ``BubblesPhase`` state machine.
///
/// Runs on the main actor. Each display frame from ``FrameDriving`` goes through
/// ``advance(to:)`` in a fixed order:
/// 1. **Motion**: device gravity (or the reviewer's virtual tilt) becomes an attractor offset and a light direction.
/// 2. **Physics**: ``BubbleSimulation`` advances in fixed time steps.
/// 3. **Snapshot**: the simulation writes a ``BubbleFrame`` interpolated between the last two steps,
///    which the Canvas layers draw. The fixed step with an interpolated snapshot follows Glenn Fiedler's
///    [Fix Your Timestep!](https://gafferongames.com/post/fix_your_timestep/).
/// 4. **Feedback**: simulation events move the phase, play haptics and sound, and set the frame pace.
///
/// Touches are handled between frames through ``send(_:)``, which writes a fresh snapshot right
/// away so the touched bubble reacts without waiting for the next tick. Navigation leaves the
/// view model only through ``Events``.
@Observable
final class BubblesViewModel: BubblesViewModelType {
    // MARK: - Nested Types

    /// Callbacks to the coordinator; the view model never navigates by itself.
    struct Events {
        /// The user tapped the last bubble, the start button.
        let onStart: EmptyAction
        /// The user tapped Skip.
        let onSkip: EmptyAction
        /// The user asked for the reviewer panel.
        let onShowReviewerPanel: EmptyAction
    }

    /// Services the scene needs; tests swap them for fakes.
    struct Dependencies {
        /// Device gravity for the tilt.
        let motion: any MotionServiceProtocol
        /// The per-frame clock.
        let frameDriver: any FrameDriving
        /// Loads portraits and the film texture before the burst.
        let assetsLoader: any SceneAssetsLoaderType
        /// Haptics and sound.
        let feedback: any FeedbackServiceProtocol
        /// Thermal state and Low Power Mode, which pick the quality tier.
        let deviceConditions: any DeviceConditionsServiceProtocol
        /// How long the hint waits after a seed released too low.
        var hintDelay = Duration.seconds(2)
        /// Seeds the simulation and the portrait shuffle; fix it for reproducible tests.
        var randomSeed = UInt64.random(in: .min ... .max)
    }

    private enum Constants {
        /// Points (pt); half of the 44 pt touch target, so small bubbles stay easy to hit.
        static let minimumHitRadius: Float = 22
        /// Points (pt) from the rest position that count as arrived.
        static let restDistance: Float = 1
        /// Points per second below which the seed counts as still.
        static let restSpeed: Float = 8
        /// Spread of the film seed of the still bubble, taken from the random seed.
        static let stillSeedSteps: UInt64 = 1000
    }

    // MARK: - Properties(public)

    /// The current step of the scene's state machine.
    var phase = BubblesPhase.idle
    /// The snapshot the Canvas layers draw, rewritten every frame.
    var frame = BubbleFrame()
    /// The scene layout from the measured view tree, or `nil` before the first measurement.
    var layout: SceneLayout?
    /// Loaded images, or `nil` while loading.
    var assets: SceneAssets?
    /// Whether the hint that invites the user to drag the seed is shown.
    var isHintVisible = false
    /// Changes each time the seed enters, so the opening can play again.
    var introID = 0
    /// The latest performance statistics, or `nil` while the overlay is off.
    var readout: PerformanceReadout?
    /// The tier picked from the device and the reviewer overrides.
    var qualityTier = QualityTier.full
    /// Whether the scene runs or shows one still bubble; from the accessibility settings and the panel.
    var mode = PresentationMode.interactive
    /// Matte rings and a solid canvas instead of the film and the colour field.
    var isMatte = false

    /// Reviewer panel switches; any change re-picks the quality tier and the mode.
    var overrides = ReviewerOverrides() {
        didSet {
            updateQuality()
            updatePresentation()
        }
    }

    /// Which person each bubble shows, shuffled on every start of the scene.
    var portraitOrder: [Int] = []

    /// The physics, created on the first layout.
    @ObservationIgnored
    var simulation: BubbleSimulation?

    /// Smooths device gravity into the attractor offset and the light direction.
    @ObservationIgnored
    var tiltMapper = TiltMapper()

    /// Frame statistics for the performance overlay.
    @ObservationIgnored
    var meter = PerformanceMeter()

    /// The previous frame's timestamp in seconds; `nil` after a pause, so the pause is not one long frame.
    @ObservationIgnored
    var lastTimestamp: Double?

    /// Seconds without touch, tilt or simulation events; picks the ``FramePace``.
    @ObservationIgnored
    var secondsSinceActivity: Double = 0

    /// The tilt offset of the previous frame, to detect the phone being moved.
    @ObservationIgnored
    var lastTiltOffset = SIMD2<Float>.zero

    /// Services injected at creation.
    @ObservationIgnored
    let dependencies: Dependencies

    /// Marks frames, steps, pops, bursts and tier changes in Instruments.
    @ObservationIgnored
    let signposter = OSSignposter.pointsOfInterest

    /// Degrades the tier at once and recovers it only after a stable period.
    @ObservationIgnored
    var governor = QualityGovernor()

    /// Spots the frames stuck waiting for a drawing surface.
    @ObservationIgnored
    var pacingMonitor = FramePacingMonitor()

    /// Scene time until which the frame rate stays at 60 Hz after stuck frames; `nil` when not held.
    @ObservationIgnored
    var pacingHoldEnd: Double?

    /// The latest conditions reported by the device, before reviewer overrides.
    var systemConditions = DeviceConditions()

    /// Scene time in seconds, summed from frame durations; stops while the scene is paused.
    @ObservationIgnored
    var clock: Double = 0

    /// The latest accessibility settings from the environment, before reviewer overrides.
    var accessibility = AccessibilitySettings()

    /// When the current opening started, until its settle beat has played.
    @ObservationIgnored
    var introStart: Double?

    /// The hint waits until the entering seed has arrived.
    @ObservationIgnored
    var isSeedEntering = false

    /// Pending delay before the hint appears after a low release.
    @ObservationIgnored
    private(set) var currentHintTask: Task<Void, Never>?

    /// Asset loading, kept so it can be cancelled when the screen goes away.
    @ObservationIgnored
    private(set) var currentPreparationTask: Task<Void, Never>?

    /// Runs feedback and listens to device conditions while the screen is shown.
    @ObservationIgnored
    private(set) var currentServicesTask: Task<Void, Never>?

    // MARK: - Properties(private)

    @ObservationIgnored
    private var isTouching = false

    @ObservationIgnored
    private var isOnScreen = false

    @ObservationIgnored
    private var isSceneActive = true

    private let events: Events

    // MARK: - Init

    /// Creates the view model; nothing runs until ``onAppear()``.
    init(dependencies: Dependencies, events: Events) {
        self.dependencies = dependencies
        self.events = events
    }

    // MARK: - Methods(public)

    /// Subscribes to frames, starts loading assets and services, and starts the frame loop.
    func onAppear() {
        isOnScreen = true
        dependencies.frameDriver.onFrame = { [weak self] tick in
            self?.advance(to: tick)
        }
        prepareAssets()
        startServices()
        updateRunning()
    }

    /// Cancels pending work and stops the frame loop and motion updates.
    func onDisappear() {
        isOnScreen = false
        currentHintTask?.cancel()
        currentPreparationTask?.cancel()
        currentPreparationTask = nil
        currentServicesTask?.cancel()
        currentServicesTask = nil
        updateRunning()
    }

    /// Pauses the scene in the background; an active touch counts as released.
    func sceneActivityChanged(isActive: Bool) {
        isSceneActive = isActive

        if !isActive {
            touchCancelled()
            dependencies.feedback.send(.suspend)
        }

        updateRunning()
    }

    /// Applies a new layout. The first one creates the simulation and plays the opening;
    /// later ones (rotation, resize) move the existing bubbles without a restart.
    func layoutChanged(_ layout: SceneLayout) {
        guard layout != self.layout else {
            return
        }

        self.layout = layout

        switch mode {
        case .interactive:
            if simulation == nil {
                startSimulation(in: layout)
            }
            else {
                simulation?.updateLayout(layout)
                writeFrame()
            }

        case .still:
            showStillBubble()
        }
    }

    /// Applies new accessibility settings; switches between the running scene and the still bubble.
    func accessibilityChanged(_ settings: AccessibilitySettings) {
        accessibility = settings
        updatePresentation()
    }

    /// Starts a touch at a point in screen space, in points (pt).
    func touchBegan(at point: CGPoint) {
        isTouching = true
        send(.touchBegan(point.vector))
    }

    /// Moves the active touch; `velocity` is in points per second. Ignored without an active touch.
    func touchMoved(to point: CGPoint, velocity: CGSize) {
        guard isTouching else {
            return
        }

        send(.touchMoved(point.vector, velocity: velocity.vector))
    }

    /// Ends the active touch; `velocity` in points per second becomes the release velocity.
    func touchEnded(velocity: CGSize) {
        guard isTouching else {
            return
        }

        isTouching = false
        send(.touchEnded(velocity: velocity.vector))
    }

    /// A gesture taken over by the system counts as a release.
    func touchCancelled() {
        touchEnded(velocity: .zero)
    }

    /// Finishes onboarding; only the last bubble, in ``BubblesPhase/lastOne``, or the still bubble can start.
    func didTapStart() {
        guard phase == .lastOne || mode == .still else {
            return
        }

        events.onStart()
    }

    /// Leaves the scene at any phase.
    func didTapSkip() {
        events.onSkip()
    }

    /// Asks the coordinator to show the reviewer panel.
    func didTapReviewerPanel() {
        events.onShowReviewerPanel()
    }

    /// Puts the seed back and plays the opening again, keeping the loaded assets.
    func didTapReplay() {
        send(.replay)
    }

    /// The single entry point of the state machine: applies an action to the current phase.
    ///
    /// Actions that do not fit the current phase are ignored.
    func send(_ action: BubblesAction) {
        switch action {
        case .touchBegan(let point):
            handleTouchBegan(at: point)
        case .touchMoved(let point, let velocity):
            guard phase == .dragging else {
                return
            }

            markActivity()

            if simulation?.dragSeed(to: point, velocity: velocity) == true {
                dependencies.feedback.send(.thresholdCrossed)
            }

            writeFrame()
        case .touchEnded(let velocity):
            guard phase == .dragging else {
                return
            }

            releaseSeed(velocity: velocity)
        case .seedCameToRest:
            guard phase == .returning else {
                return
            }

            phase = .idle
        case .simulationReported(let events):
            handle(events)
        case .replay:
            restart()
        }
    }

    /// Picks the mode and the matte look from the accessibility settings and the panel.
    func updatePresentation() {
        let isMatte = overrides.isMatte ?? accessibility.isReduceTransparencyOn

        if isMatte != self.isMatte {
            self.isMatte = isMatte
        }

        let mode = overrides.presentation ?? (accessibility.prefersStill ? .still : .interactive)

        guard mode != self.mode else {
            return
        }

        self.mode = mode
        applyMode()
    }

    /// Picks the tier from the device and the panel. Applied without restarting the scene.
    func updateQuality() {
        var conditions = systemConditions
        conditions.thermal = overrides.thermal ?? conditions.thermal
        conditions.isLowPowerModeEnabled = overrides.isLowPowerModeEnabled ?? conditions.isLowPowerModeEnabled

        let tier = governor.update(conditions, at: clock)

        guard tier != qualityTier || simulation?.budget != budget(for: tier) else {
            return
        }

        if tier != qualityTier {
            signposter.emitEvent("TierChange")
            qualityTier = tier
        }

        simulation?.setBudget(budget(for: tier))
        applyFrameRateCeiling()
        markActivity()
    }

    /// Asks the driver for the tier's rate, or for 60 Hz while stuck frames hold it down.
    func applyFrameRateCeiling() {
        let ceiling = pacingHoldEnd == nil
            ? qualityTier.frameRateCeiling
            : min(qualityTier.frameRateCeiling, QualityTier.reduced.frameRateCeiling)

        dependencies.frameDriver.setFrameRateCeiling(ceiling)
    }

    /// Resets the inactivity timer and asks for the interactive frame rate.
    func markActivity() {
        secondsSinceActivity = 0
        dependencies.frameDriver.setPace(.interactive)
    }

    /// Writes the simulation's interpolated state into ``frame`` for drawing.
    func writeFrame() {
        simulation?.write(into: &frame)
    }

    /// Whether the seed sits at its rest position and has almost stopped.
    func isSeedAtRest() -> Bool {
        guard let simulation else {
            return false
        }

        guard let position = simulation.seedPosition else {
            return false
        }

        guard let layout else {
            return false
        }

        return simd_distance(position, layout.seedRest) < Constants.restDistance
            && simd_length(simulation.bodies[0].velocity) < Constants.restSpeed
    }

    // MARK: - Methods(private)

    private func handleTouchBegan(at point: SIMD2<Float>) {
        markActivity()
        dependencies.feedback.send(.prepare)

        switch phase {
        case .idle, .returning:
            guard simulation?.grabSeed(at: point, minimumHitRadius: Constants.minimumHitRadius) == true else {
                return
            }

            currentHintTask?.cancel()
            isHintVisible = false
            isSeedEntering = false
            phase = .dragging
            dependencies.feedback.send(.grab)
        case .bursting, .floating:
            pop(at: point)
        case .dragging, .lastOne:
            break
        }
    }

    private func startSimulation(in layout: SceneLayout) {
        var simulation = BubbleSimulation(layout: layout, seed: dependencies.randomSeed)
        simulation.placeSeed(isEntering: true)
        simulation.setBudget(budget(for: qualityTier))
        isHintVisible = false
        isSeedEntering = true
        startIntro()
        self.simulation = simulation
        // A fresh frame, so film grids from an earlier scene can never be taken as current.
        frame = BubbleFrame()
        writeFrame()
    }

    /// The still mode stops the scene; the interactive mode starts it, or plays the opening again.
    private func applyMode() {
        switch mode {
        case .still:
            touchCancelled()
            currentHintTask?.cancel()
            isHintVisible = false
            isSeedEntering = false
            introStart = nil
            showStillBubble()

        case .interactive:
            if let layout, simulation == nil {
                startSimulation(in: layout)
            }
            else if simulation != nil {
                restart()
            }
        }

        updateRunning()
    }

    /// One bubble with the "you" mark and a frozen film; no simulation is created.
    private func showStillBubble() {
        guard let layout else {
            return
        }

        if portraitOrder.isEmpty {
            portraitOrder = Array(Person.catalog.indices)
        }

        let seed = Float(dependencies.randomSeed % Constants.stillSeedSteps) / Float(Constants.stillSeedSteps)
        frame = StillBubble.frame(in: layout, seed: seed)
    }

    private func pop(at point: SIMD2<Float>) {
        guard let id = simulation?.bubble(at: point, minimumHitRadius: Constants.minimumHitRadius) else {
            return
        }

        guard let sizeClass = simulation?.pop(id, at: point) else {
            return
        }

        let pan = layout.map { layout in
            2 * point.x / layout.size.x - 1
        } ?? 0
        dependencies.feedback.send(.pop(sizeClass, pan: pan))
        signposter.emitEvent("Pop")
        // The touched bubble reacts in this frame, without waiting for the next tick.
        writeFrame()

        if simulation?.isFinale == true {
            phase = .lastOne
        }
    }

    private func releaseSeed(velocity: SIMD2<Float>) {
        guard let position = simulation?.seedPosition else {
            return
        }

        guard let layout else {
            return
        }

        if layout.opensSeed(releasedAt: position, velocity: velocity) {
            signposter.emitEvent("Burst")
            dependencies.feedback.send(.burst)
            simulation?.beginBurst(releaseVelocity: velocity)
            phase = .bursting
        }
        else {
            simulation?.releaseSeed(velocity: velocity)
            phase = .returning
            scheduleHint()
        }

        writeFrame()
    }

    private func handle(_ events: SimulationEvents) {
        if events.contains(.burstFinished), phase == .bursting {
            phase = .floating
        }

        if events.contains(.oneLeft) {
            phase = .lastOne
        }
    }

    private func restart() {
        currentHintTask?.cancel()
        isTouching = false
        simulation?.placeSeed(isEntering: true)
        phase = .idle
        isHintVisible = false
        isSeedEntering = true
        startIntro()
        markActivity()
        writeFrame()
    }

    /// Portraits, film table and shader pipeline, ready before the seed is released.
    private func prepareAssets() {
        guard assets == nil else {
            return
        }

        guard currentPreparationTask == nil else {
            return
        }

        currentPreparationTask = Task { [loader = dependencies.assetsLoader] in
            let loaded = await loader.load()

            guard !Task.isCancelled else {
                return
            }

            assets = loaded
        }
    }

    private func startIntro() {
        introID += 1
        introStart = clock

        var generator = SeededGenerator(seed: dependencies.randomSeed &+ UInt64(introID))
        portraitOrder = Person.catalog.indices.shuffled(using: &generator)
    }

    /// Feedback and device conditions live as long as the screen is on.
    private func startServices() {
        guard currentServicesTask == nil else {
            return
        }

        let feedback = dependencies.feedback
        let conditions = dependencies.deviceConditions

        currentServicesTask = Task {
            await withDiscardingTaskGroup { group in
                group.addTask {
                    await feedback.run()
                }
                group.addTask {
                    for await state in conditions.conditions() {
                        await self.conditionsChanged(state)
                    }
                }
            }
        }
    }

    private func conditionsChanged(_ conditions: DeviceConditions) {
        systemConditions = conditions
        updateQuality()
    }

    private func budget(for tier: QualityTier) -> Int {
        tier.budget(initialCount: layout?.bubbleCount ?? BubbleSimulation.capacity)
    }

    private func scheduleHint() {
        currentHintTask?.cancel()
        currentHintTask = Task { [delay = dependencies.hintDelay] in
            do {
                try await Task.sleep(for: delay)
                isHintVisible = true
            }
            catch {
                // Cancelled because the seed was grabbed again or the screen went away.
            }
        }
    }

    private func updateRunning() {
        if isOnScreen, isSceneActive, mode == .interactive {
            markActivity()
            dependencies.motion.start()
            dependencies.frameDriver.start()
        }
        else {
            dependencies.frameDriver.stop()
            dependencies.motion.stop()
            // The next tick must not see the pause as one long frame.
            lastTimestamp = nil
        }
    }
}
