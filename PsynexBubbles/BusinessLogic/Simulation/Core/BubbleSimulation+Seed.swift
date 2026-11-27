//
//  BubbleSimulation+Seed.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd

nonisolated extension BubbleSimulation {
    // MARK: - Properties(public)

    /// Position of the seed in points, or `nil` once the scene has opened.
    var seedPosition: SIMD2<Float>? {
        guard count >= 1 else {
            return nil
        }

        guard bodies[0].state == .seed else {
            return nil
        }

        return bodies[0].position
    }

    // MARK: - Methods(public)

    /// Replaces the scene with the single seed.
    /// - Parameter isEntering: The seed slides up from below the screen and grows in.
    mutating func placeSeed(isEntering: Bool = false) {
        count = 1
        seedGrab = nil
        isSeedPastThreshold = false
        isBurstRunning = false
        isFinale = false
        pendingEvents = []

        var body = BubbleBody()
        body.state = .seed
        body.position = isEntering ? SIMD2(layout.seedRest.x, layout.size.y + configuration.seedRadius) : layout.seedRest
        body.previousPosition = body.position
        body.stateAge = isEntering ? -configuration.seedEntryDelay : .infinity
        body.radius = configuration.seedRadius
        body.targetRadius = configuration.seedRadius
        body.seed = generator.nextUnit()
        bodies[0] = body
        FilmFlow.seed(&films[0], seed: body.seed)
        filmVersion += 1
    }

    /// Takes hold of the seed, also while it is returning.
    /// - Parameters:
    ///   - finger: Touch point in scene points.
    ///   - minimumHitRadius: Smallest grab radius in points.
    /// - Returns: `false` when the touch misses the seed.
    mutating func grabSeed(at finger: SIMD2<Float>, minimumHitRadius: Float) -> Bool {
        guard let position = seedPosition else {
            return false
        }

        guard simd_distance(finger, position) <= max(bodies[0].radius + configuration.seedGrabMargin, minimumHitRadius) else {
            return false
        }

        seedGrab = (finger, position)
        bodies[0].velocity = .zero
        bodies[0].previousPosition = position

        return true
    }

    /// Moves the grabbed seed with the finger in the same frame, 1:1, keeping the grab offset.
    /// - Parameters:
    ///   - finger: Touch point in scene points.
    ///   - velocity: Finger velocity in pt/s; stretches the seed along its motion.
    /// - Returns: `true` when the seed has just risen past the midline.
    mutating func dragSeed(to finger: SIMD2<Float>, velocity: SIMD2<Float>) -> Bool {
        guard let grab = seedGrab else {
            return false
        }

        guard seedPosition != nil else {
            return false
        }

        let radius = SIMD2<Float>(repeating: bodies[0].radius)
        let position = simd_clamp(grab.position + finger - grab.finger, radius, layout.size - radius)

        bodies[0].position = position
        bodies[0].previousPosition = position
        bodies[0].velocity = velocity
        updateSeedRadius()

        let wasPast = isSeedPastThreshold
        // Hysteresis keeps the tick from repeating while the finger rests on the line.
        let line = layout.midline + (wasPast ? configuration.thresholdHysteresis : 0)
        isSeedPastThreshold = position.y < line

        return isSeedPastThreshold && !wasPast
    }

    /// Lets the seed go, keeping the gesture velocity.
    ///
    /// - Parameter velocity: Release velocity in pt/s.
    mutating func releaseSeed(velocity: SIMD2<Float>) {
        guard seedGrab != nil else {
            return
        }

        guard seedPosition != nil else {
            return
        }

        seedGrab = nil
        isSeedPastThreshold = false
        bodies[0].velocity = velocity
    }

    /// Grows the seed on its way from the rest point to the midline.
    mutating func updateSeedRadius() {
        let travel = layout.seedRest.y - layout.midline

        guard travel > 0 else {
            return
        }

        let progress = min(max((layout.seedRest.y - bodies[0].position.y) / travel, 0), 1)
        let radius = simd_mix(configuration.seedRadius, configuration.seedRaisedRadius, progress)
        bodies[0].radius = radius * entryScale(age: bodies[0].stateAge)
    }

    // MARK: - Methods(private)

    /// Step response of a damped spring from the entry scale to one.
    ///
    /// The closed-form underdamped step response
    /// `1 - (1 - s₀) e^(-ζωt) (cos ω_d t + ζω / ω_d sin ω_d t)`, where `s₀` is the entry scale.
    ///
    /// - Parameter age: Seconds since the entry began, or `.infinity` for a seed that did not enter.
    private func entryScale(age: Float) -> Float {
        guard age.isFinite else {
            return 1
        }

        guard age > 0 else {
            return configuration.seedEntryScale
        }

        let zeta = configuration.seedEntryDampingRatio
        let omega = 2 * Float.pi / configuration.seedEntryResponse
        let damped = omega * (1 - zeta * zeta).squareRoot()
        let envelope = exp(-zeta * omega * age)
        let oscillation = cos(damped * age) + zeta * omega / damped * sin(damped * age)

        return 1 - (1 - configuration.seedEntryScale) * envelope * oscillation
    }
}
