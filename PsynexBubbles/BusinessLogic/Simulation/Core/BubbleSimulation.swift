//
//  BubbleSimulation.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd

/// Things that happened during a call to ``BubbleSimulation/advance(by:input:)``.
nonisolated struct SimulationEvents: OptionSet, Sendable {
    // MARK: - Properties(static)

    /// Every bubble of the burst has finished spawning.
    static let burstFinished = Self(rawValue: 1 << 0)
    /// Only one bubble is left to pop: the finale starts.
    static let oneLeft = Self(rawValue: 1 << 1)

    // MARK: - Properties(public)

    /// Bit mask of the events.
    let rawValue: Int
}

/// Input that changes from frame to frame.
nonisolated struct SimulationInput: Sendable {
    /// Shift of the attractor from the center of the scene, driven by tilt.
    ///
    /// In points.
    var attractorOffset = SIMD2<Float>.zero
    /// Direction the film drains in, in screen axes. Follows the tilt.
    ///
    /// A unit vector; `(0, 1)` is straight down.
    var drain = SIMD2<Float>(0, 1)
}

/// Bubble physics as a pure value: it knows nothing about UI frameworks or wall-clock time.
///
/// The state advances in fixed steps, so the motion is the same at 60 and 120 Hz.
/// Storage is inline and a step allocates nothing.
///
/// The fixed step with an accumulator and interpolated drawing follows Glenn Fiedler,
/// "Fix Your Timestep!": https://gafferongames.com/post/fix_your_timestep/
nonisolated struct BubbleSimulation: Sendable {
    // MARK: - Properties(static)

    /// Most bubbles a scene can hold. The inline arrays repeat it as a literal.
    static let capacity = 40

    /// Distances below this are treated as coincident points, which have no direction.
    static let coincidence: Float = 0.001

    /// The film moves slowly, so it advances once every this many physics steps.
    static let filmStepInterval = 4

    /// Absorbs rounding, so a frame of exactly N steps does not lose one.
    static let stepTolerance: Float = 0.999

    // MARK: - Properties(public)

    /// Tuning constants, fixed for the life of the simulation.
    let configuration: SimulationConfiguration

    /// Inline storage: the generic size must be a literal and equals `capacity`.
    var bodies = InlineArray<40, BubbleBody>(repeating: BubbleBody())

    /// Number of bodies in use at the front of ``bodies``.
    var count = 0
    /// Simulation time in seconds, advanced by whole steps.
    var time: Float = 0
    /// Source of all randomness, so the same seed replays the same scene.
    var generator: SeededGenerator
    /// The slow air currents the bubbles drift with.
    var airFlow: AirFlow
    /// Events raised during steps, returned and cleared by ``advance(by:input:)``.
    var pendingEvents = SimulationEvents()

    /// Finger and seed positions in points when the grab began, or `nil` while the seed is free.
    ///
    /// Their difference keeps the grab offset while dragging, so the seed does not jump to the finger.
    var seedGrab: (finger: SIMD2<Float>, position: SIMD2<Float>)?
    /// Whether the dragged seed is above the midline, with hysteresis.
    var isSeedPastThreshold = false

    /// `true` from the start of the burst until every bubble has finished spawning.
    var isBurstRunning = false
    /// `true` once one bubble is left and it grows into the start button.
    var isFinale = false
    /// Simulation time in seconds when the finale began.
    var finaleStart: Float = 0
    /// Most bubbles allowed on screen by the current ``QualityTier``.
    var budget = 40

    /// Allocated once; large enough that inline storage would not fit small thread stacks.
    var films = ContiguousArray(repeating: FilmPatch(), count: 40)

    /// Work buffer for ``FilmFlow``, reused so a step allocates nothing.
    var filmScratch = [Float](repeating: 0, count: FilmPatch.count)
    /// Physics steps counted to run the film every ``filmStepInterval`` steps.
    var filmTick = 0
    /// Goes up whenever any film changes, so ``write(into:)`` copies the grids only when they did.
    var filmVersion = 0

    /// Pairs that touched in the previous step, one bit per pair. Only a new contact squishes.
    var contacts = InlineArray<40, UInt64>(repeating: 0)

    /// Bubbles the user still has to pop.
    var remainingCount: Int {
        var remaining = 0

        for index in 0..<count where bodies[index].isRemaining {
            remaining += 1
        }

        return remaining
    }

    /// Current screen geometry. Change it with ``updateLayout(_:)``.
    private(set) var layout: SceneLayout

    // MARK: - Properties(private)

    /// Frame time in seconds not yet consumed by a whole step; also the interpolation share.
    private var accumulator: Float = 0

    // MARK: - Init

    /// Creates an empty simulation. Call ``placeSeed(isEntering:)`` to start the scene.
    ///
    /// - Parameters:
    ///   - layout: Screen geometry in points.
    ///   - seed: Seed of the ``SeededGenerator``; the same seed gives the same scene.
    ///   - configuration: Tuning constants.
    init(layout: SceneLayout, seed: UInt64, configuration: SimulationConfiguration = .standard) {
        var generator = SeededGenerator(seed: seed)
        airFlow = AirFlow(width: layout.size.x, generator: &generator)
        self.generator = generator
        self.layout = layout
        self.configuration = configuration
    }

    // MARK: - Methods(public)

    /// Adopts a new screen geometry, for example after a safe-area change.
    mutating func updateLayout(_ layout: SceneLayout) {
        // A resting seed follows the new rest point on its own spring.
        self.layout = layout
    }

    /// Advances by the duration of a display frame in fixed steps.
    ///
    /// Time left over after the last whole step stays in the accumulator for the next frame and for
    /// interpolation, so the motion does not depend on the display rate.
    ///
    /// - Parameters:
    ///   - frameDuration: Seconds since the previous frame, capped at
    ///     ``SimulationConfiguration/maximumFrameDuration`` so a stall does not run hundreds of steps.
    ///   - input: Tilt and drain direction for this frame.
    /// - Returns: The events raised during the steps.
    mutating func advance(by frameDuration: Float, input: SimulationInput) -> SimulationEvents {
        accumulator += min(max(frameDuration, 0), configuration.maximumFrameDuration)

        // The tolerance keeps rounding from dropping a step at exact multiples of the step.
        while accumulator >= configuration.timeStep * Self.stepTolerance {
            step(input: input)
            accumulator -= configuration.timeStep
        }

        accumulator = max(accumulator, 0)

        let events = pendingEvents
        pendingEvents = []

        return events
    }

    /// Writes the state interpolated between the last two steps.
    ///
    /// Only visible bubbles are written. The frame is cleared first, so one frame value can be reused
    /// every display frame without allocating. The film grids change 30 times a second, so they are
    /// copied only when a film or the set of visible bubbles changed.
    func write(into frame: inout BubbleFrame) {
        frame.removeAll()
        frame.time = time
        frame.finaleAge = isFinale ? time - finaleStart : 0

        var visible: UInt64 = 0

        for index in 0..<count where bodies[index].isVisible {
            visible |= 1 << UInt64(index)
        }

        let needsFilms = frame.needsFilms(version: filmVersion, visible: visible)

        if needsFilms {
            frame.beginFilms(version: filmVersion, visible: visible)
        }

        for index in 0..<count where bodies[index].isVisible {
            let body = bodies[index]

            frame.append(
                BubbleSprite(
                    id: BubbleID(rawValue: index),
                    kind: body.state == .seed ? .seed : .person,
                    center: interpolatedPosition(of: index),
                    radius: body.radius,
                    opacity: opacity(of: body),
                    seed: body.seed,
                    deformation: DeformationSpring.limited(body.deformation, to: configuration.deformationLimit),
                    popAge: body.state == .popping ? body.stateAge : nil,
                    popOrigin: body.popOrigin,
                    isLast: isFinale && body.isRemaining
                )
            )

            if needsFilms {
                frame.appendFilm(films[index])
            }
        }
    }

    /// The bubble under a touch. Small bubbles keep a target of at least `minimumHitRadius`.
    ///
    /// - Parameters:
    ///   - point: Touch point in scene points.
    ///   - minimumHitRadius: Smallest touch radius in points.
    /// - Returns: The bubble closest to the point relative to its reach, or `nil` when no live bubble
    ///   is under it.
    func bubble(at point: SIMD2<Float>, minimumHitRadius: Float) -> BubbleID? {
        var best: (id: BubbleID, distance: Float)?

        for index in 0..<count {
            let body = bodies[index]

            guard body.state == .alive || body.state == .spawning else {
                continue
            }

            let reach = max(body.radius, minimumHitRadius)
            let distance = simd_distance(point, interpolatedPosition(of: index)) / reach

            if distance <= 1, distance < (best?.distance ?? .infinity) {
                best = (BubbleID(rawValue: index), distance)
            }
        }

        return best?.id
    }

    /// Position between the last two steps, by the share of a step left in the accumulator.
    ///
    /// Drawing this instead of the raw step position keeps motion smooth when the display rate is not
    /// a multiple of the 120 Hz physics rate.
    func interpolatedPosition(of index: Int) -> SIMD2<Float> {
        let share = min(accumulator / configuration.timeStep, 1)
        let body = bodies[index]

        return simd_mix(body.previousPosition, body.position, SIMD2(repeating: share))
    }

    // MARK: - Methods(private)

    /// One fixed physics step: lifecycle, forces, contacts, pressure waves, wobble and film, in that order.
    private mutating func step(input: SimulationInput) {
        time += configuration.timeStep

        updateLifecycle()
        applyForces(input: input)
        resolveConstraints()
        deliverPressureWaves()
        updateDeformation()
        updateFilms(drain: input.drain)
    }

    /// The film moves slowly, so it is advanced at a quarter of the physics rate.
    private mutating func updateFilms(drain: SIMD2<Float>) {
        filmTick += 1

        guard filmTick.isMultiple(of: Self.filmStepInterval) else {
            return
        }

        filmVersion += 1

        for index in 0..<count where bodies[index].isVisible {
            FilmFlow.step(
                &films[index],
                scratch: &filmScratch,
                dt: configuration.timeStep * Float(Self.filmStepInterval),
                drive: FilmFlow.Drive(
                    time: time,
                    velocity: bodies[index].velocity,
                    radius: bodies[index].radius,
                    drain: drain
                )
            )
        }
    }

    /// Fade in while spawning and fade out while retiring, from 0 to 1.
    private func opacity(of body: BubbleBody) -> Float {
        switch body.state {
        case .spawning:
            min(body.stateAge / configuration.spawnFadeDuration, 1)

        case .retiring:
            body.delay > 0 ? 1 : max(1 - body.stateAge / configuration.retireDuration, 0)

        default:
            1
        }
    }
}
