//
//  BubbleSimulation+Lifecycle.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd

nonisolated extension BubbleSimulation {
    // MARK: - Methods(public)

    /// Opens the seed: the people bubbles fly out of it one after another.
    ///
    /// - Parameter releaseVelocity: Velocity of the release gesture in pt/s; a faster swipe widens the fan.
    mutating func beginBurst(releaseVelocity: SIMD2<Float>) {
        let origin = seedPosition ?? layout.seedRest
        let total = min(layout.bubbleCount, Self.capacity)

        seedGrab = nil
        isSeedPastThreshold = false
        isBurstRunning = true
        isFinale = false
        contacts = InlineArray(repeating: 0)
        count = total
        budget = min(budget, total)

        for index in 0..<total {
            let shot = BurstEmitter.shot(
                index: index,
                count: total,
                releaseVelocity: releaseVelocity,
                generator: &generator
            )
            let sizeClass = randomSizeClass()

            var body = BubbleBody()
            body.state = .pending
            body.delay = shot.delay
            body.position = origin
            body.previousPosition = origin
            body.velocity = shot.velocity
            body.sizeClass = sizeClass
            body.targetRadius = sizeClass.baseRadius * layout.radiusScale
            body.seed = generator.nextUnit()
            body.deformation = configuration.spawnStretch * DeformationSpring.axis(along: shot.velocity)
            bodies[index] = body
            FilmFlow.seed(&films[index], seed: body.seed)
            films[index].previousVelocity = shot.velocity
            filmVersion += 1
        }

        applyBudget()
    }

    /// Pops a bubble from the touch point.
    /// - Parameters:
    ///   - id: The bubble under the touch.
    ///   - point: Touch point in scene points; the film tears open from there.
    /// - Returns: The size of the popped bubble, or `nil` when it cannot be popped.
    mutating func pop(_ id: BubbleID, at point: SIMD2<Float>) -> BubbleSizeClass? {
        let index = id.rawValue

        guard !isFinale else {
            return nil
        }

        guard index < count else {
            return nil
        }

        guard bodies[index].state == .alive || bodies[index].state == .spawning else {
            return nil
        }

        let offset = (point - bodies[index].position) / max(bodies[index].radius, 1)
        let length = simd_length(offset)

        bodies[index].state = .popping
        bodies[index].stateAge = 0
        bodies[index].velocity = .zero
        bodies[index].popOrigin = length > 1 ? offset / length : offset
        bodies[index].deformationVelocity -= configuration.popDent * DeformationSpring.axis(along: offset)

        sendPressureWave(from: index)
        startFinaleIfNeeded()

        return bodies[index].sizeClass
    }

    /// Sets how many bubbles may be on screen. Extra ones shrink away and can come back later.
    mutating func setBudget(_ budget: Int) {
        self.budget = max(budget, 1)
        applyBudget()
    }

    /// Advances the state of every bubble by one step and raises ``SimulationEvents/burstFinished``.
    mutating func updateLifecycle() {
        var isStillSpawning = false

        for index in 0..<count {
            var body = bodies[index]

            switch body.state {
            case .pending:
                appear(&body)
            case .spawning:
                grow(&body)
            case .alive where isFinale:
                swell(&body)
            case .popping:
                burstOpen(&body)
            case .retiring:
                shrink(&body)
            case .seed, .alive, .dormant, .popped:
                break
            }

            isStillSpawning = isStillSpawning || body.state == .pending || body.state == .spawning
            bodies[index] = body
        }

        if count >= 1, bodies[0].state == .seed {
            bodies[0].stateAge += configuration.timeStep
            updateSeedRadius()
        }

        if isBurstRunning, !isStillSpawning {
            isBurstRunning = false
            pendingEvents.insert(.burstFinished)
        }
    }

    /// Counts down pending pressure waves and applies the ones that arrive in this step.
    mutating func deliverPressureWaves() {
        for index in 0..<count {
            guard let delay = bodies[index].waveDelay else {
                continue
            }

            guard delay <= 0 else {
                bodies[index].waveDelay = delay - configuration.timeStep
                continue
            }

            if bodies[index].isCollidable {
                bodies[index].velocity += bodies[index].wavePush
                bodies[index].deformationVelocity += bodies[index].waveStretch
            }

            bodies[index].waveDelay = nil
            bodies[index].wavePush = .zero
            bodies[index].waveStretch = .zero
        }
    }

    // MARK: - Methods(private)

    /// Launches a pending bubble once its delay has run out.
    private func appear(_ body: inout BubbleBody) {
        body.delay -= configuration.timeStep

        guard body.delay <= 0 else {
            return
        }

        body.state = .spawning
        body.stateAge = 0
        body.radius = body.targetRadius * configuration.spawnInitialScale
    }

    /// Grows a spawning bubble on an ease-out curve, then marks it alive.
    private func grow(_ body: inout BubbleBody) {
        body.stateAge += configuration.timeStep

        let progress = min(body.stateAge / configuration.spawnGrowthDuration, 1)
        let eased = 1 - (1 - progress) * (1 - progress)
        body.radius = body.targetRadius * simd_mix(configuration.spawnInitialScale, 1, eased)

        if progress >= 1 {
            body.state = .alive
        }
    }

    /// Grows the last bubble into the start button, which then breathes slowly.
    private func swell(_ body: inout BubbleBody) {
        let phase = 2 * Float.pi * (time - finaleStart) / configuration.finaleBreathPeriod
        let breath = 1 + configuration.finaleBreathDepth * sin(phase)
        let target = layout.size.x * configuration.finaleRadiusShare * breath
        body.radius += (target - body.radius) * (1 - exp(-configuration.timeStep / configuration.finaleGrowthTime))
    }

    /// Ages the pop animation and marks the bubble popped when it ends.
    private func burstOpen(_ body: inout BubbleBody) {
        body.stateAge += configuration.timeStep

        if body.stateAge >= configuration.popDuration {
            body.state = .popped
        }
    }

    /// Waits out the stagger delay, then shrinks the bubble linearly until it is dormant.
    private func shrink(_ body: inout BubbleBody) {
        guard body.delay <= 0 else {
            body.delay -= configuration.timeStep
            return
        }

        body.stateAge += configuration.timeStep

        let progress = min(body.stateAge / configuration.retireDuration, 1)
        body.radius = body.targetRadius * (1 - progress)

        if progress >= 1 {
            body.state = .dormant
        }
    }

    /// Draws a size class with the probabilities given by ``BubbleSizeClass/weight``.
    private mutating func randomSizeClass() -> BubbleSizeClass {
        let total = BubbleSizeClass.allCases.reduce(0) { sum, sizeClass in
            sum + sizeClass.weight
        }
        var ticket = Int(generator.nextUnit() * Float(total))

        for sizeClass in BubbleSizeClass.allCases {
            if ticket < sizeClass.weight {
                return sizeClass
            }

            ticket -= sizeClass.weight
        }

        return .medium
    }

    /// Sends a pressure wave from a popped bubble to every collidable neighbour.
    ///
    /// The wave arrives after distance / ``SimulationConfiguration/popWaveSpeed``, and its strength falls
    /// off with the square of the distance.
    private mutating func sendPressureWave(from source: Int) {
        let origin = bodies[source].position
        let radius = bodies[source].radius

        for index in 0..<count where index != source && bodies[index].isCollidable {
            let delta = bodies[index].position - origin
            let distance = max(simd_length(delta), radius)
            let falloff = (radius / distance) * (radius / distance)
            let direction = delta / distance
            let delay = distance / configuration.popWaveSpeed

            bodies[index].waveDelay = min(bodies[index].waveDelay ?? delay, delay)
            bodies[index].wavePush += direction * (configuration.popWavePush * falloff)
            bodies[index].waveStretch += DeformationSpring.axis(along: direction) * (configuration.popWaveStretch * falloff)
        }
    }

    /// Starts the finale when one bubble is left, and makes sure that bubble is alive and visible.
    private mutating func startFinaleIfNeeded() {
        guard !isFinale else {
            return
        }

        guard remainingCount == 1 else {
            return
        }

        isFinale = true
        finaleStart = time
        pendingEvents.insert(.oneLeft)

        for index in 0..<count where bodies[index].isRemaining && bodies[index].state != .alive {
            bodies[index].state = .alive
            bodies[index].radius = max(bodies[index].radius, bodies[index].targetRadius * configuration.spawnInitialScale)
        }
    }

    /// Retires the outermost bubbles above the budget, or brings removed ones back.
    private mutating func applyBudget() {
        guard !isFinale else {
            return
        }

        guard count > 1 || bodies[0].state != .seed else {
            return
        }

        var excess = remainingCount - budget
        var order = 0

        while excess > 0, let index = outermostRemaining() {
            if bodies[index].state == .pending {
                bodies[index].state = .dormant
            }
            else {
                bodies[index].state = .retiring
                bodies[index].stateAge = 0
                bodies[index].delay = Float(order) * configuration.retireStagger
                bodies[index].targetRadius = fullRadius(of: bodies[index])
                order += 1
            }

            excess -= 1
        }

        var arrivals = 0

        for index in 0..<count where excess < 0 {
            switch bodies[index].state {
            case .retiring:
                // Still on screen: it simply grows back.
                bodies[index].state = .spawning
                bodies[index].stateAge = growthAge(forScale: bodies[index].radius / max(bodies[index].targetRadius, 1))
            case .dormant:
                enterFromEdge(index, delay: Float(arrivals) * configuration.returnStagger)
                arrivals += 1
            default:
                continue
            }

            excess += 1
        }
    }

    /// The remaining bubble farthest from the center, preferring ones that have not launched yet.
    private func outermostRemaining() -> Int? {
        let center = layout.contentRect.center
        var result: (index: Int, distance: Float)?

        for index in 0..<count where bodies[index].isRemaining {
            // Bubbles that have not appeared yet are the cheapest to drop.
            let distance = bodies[index].state == .pending
                ? Float.greatestFiniteMagnitude
                : simd_distance_squared(bodies[index].position, center)

            if distance >= (result?.distance ?? -1) {
                result = (index, distance)
            }
        }

        return result?.index
    }

    /// Full radius in points of the bubble's size on this screen.
    private func fullRadius(of body: BubbleBody) -> Float {
        body.sizeClass.baseRadius * layout.radiusScale
    }

    /// Inverse of the spawn ease-out: the age at which a growing bubble has `scale`, so a retiring
    /// bubble can grow back without a jump.
    private func growthAge(forScale scale: Float) -> Float {
        let range = 1 - configuration.spawnInitialScale
        let eased = min(max((scale - configuration.spawnInitialScale) / range, 0), 1)

        return configuration.spawnGrowthDuration * (1 - (1 - eased).squareRoot())
    }

    /// Sends a dormant bubble back in from the left or the right edge.
    private mutating func enterFromEdge(_ index: Int, delay: Float) {
        let radius = fullRadius(of: bodies[index])
        let isLeft = generator.nextUnit() < 0.5
        let heights = configuration.returnHeights
        let height = layout.size.y * generator.next(in: heights)
        let position = SIMD2(isLeft ? -radius : layout.size.x + radius, height)

        bodies[index].state = .pending
        bodies[index].delay = delay
        bodies[index].stateAge = 0
        bodies[index].position = position
        bodies[index].previousPosition = position
        bodies[index].velocity = SIMD2(isLeft ? configuration.returnSpeed : -configuration.returnSpeed, 0)
        bodies[index].targetRadius = radius
        // The center starts one radius outside, so the whole bubble is two radii past the edge.
        bodies[index].entryAllowance = 2 * radius
        bodies[index].deformation = .zero
        bodies[index].deformationVelocity = .zero
    }
}
