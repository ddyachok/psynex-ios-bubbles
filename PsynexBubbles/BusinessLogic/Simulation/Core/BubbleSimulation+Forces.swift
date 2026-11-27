//
//  BubbleSimulation+Forces.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd

nonisolated extension BubbleSimulation {
    // MARK: - Methods(public)

    /// Integrates velocity, then position, for one step (semi-implicit Euler).
    ///
    /// Floating bubbles feel air drag, the pull to the attractor and the edge spring. The free seed
    /// returns to its rest point, and in the finale the last bubble is pulled to the center. Contacts
    /// are solved afterwards, in ``resolveConstraints()``.
    mutating func applyForces(input: SimulationInput) {
        let dt = configuration.timeStep
        let attractor = layout.contentRect.center + input.attractorOffset

        for index in 0..<count {
            var body = bodies[index]
            body.previousPosition = body.position

            switch body.state {
            case .pending, .dormant, .popped:
                continue
            case .popping:
                body.velocity = .zero
            case .seed:
                guard seedGrab == nil else {
                    // A finger that stops moving sends no events, so the drag stretch fades.
                    bodies[index].velocity *= exp(-dt / configuration.heldSeedVelocityDecay)
                    continue
                }

                // Waiting below the screen for its turn in the opening.
                guard body.stateAge >= 0 else {
                    continue
                }

                let acceleration = seedAcceleration(of: body)
                body.velocity += acceleration * dt
                body.position += body.velocity * dt
            case .spawning, .alive, .retiring:
                let acceleration = isFinale
                    ? finaleAcceleration(of: body)
                    : floatingAcceleration(of: body, attractor: attractor)

                body.velocity += acceleration * dt
                body.velocity = limitedSpeed(body.velocity)
                body.position += body.velocity * dt
                applyAccelerationStretch(acceleration, to: &body)
            }

            bodies[index] = body
        }
    }

    /// Separates overlapping bubbles, then keeps them inside the scene and off the exclusions.
    ///
    /// Position-based contact after Müller et al., "Position Based Dynamics" (2007):
    /// https://matthias-research.github.io/pages/publications/posBasedDyn.pdf
    mutating func resolveConstraints() {
        shrinkEntryAllowances()

        for iteration in 0..<configuration.collisionIterations {
            for first in 0..<count where bodies[first].isCollidable {
                for second in (first + 1)..<count where bodies[second].isCollidable {
                    separate(first, second, exchangesVelocity: iteration == 0)
                }
            }

            for index in 0..<count where bodies[index].isCollidable {
                contain(index)
                exclude(index)
            }
        }

        // Position-based contact: the velocity follows from where the solver put the bubble, so
        // resting contacts stay at rest instead of fighting the pull every step.
        for index in 0..<count where bodies[index].isCollidable {
            bodies[index].velocity = (bodies[index].position - bodies[index].previousPosition) / configuration.timeStep
        }
    }

    // MARK: - Methods(private)

    /// Walks arriving bubbles inside at a steady rate, so a crowded edge cannot keep them out.
    private mutating func shrinkEntryAllowances() {
        let travel = configuration.entrySpeed * configuration.timeStep

        for index in 0..<count where bodies[index].isCollidable && bodies[index].entryAllowance > 0 {
            bodies[index].entryAllowance = max(bodies[index].entryAllowance - travel, 0)
        }
    }

    /// Air drag, the pull to the attractor and the edge spring, in pt/s².
    ///
    /// The pull grows linearly near the attractor and levels off beyond
    /// ``SimulationConfiguration/attractionFalloff``, so distant bubbles glide in. The edge spring acts
    /// only on bubbles that are fully inside.
    private func floatingAcceleration(of body: BubbleBody, attractor: SIMD2<Float>) -> SIMD2<Float> {
        let air = airFlow.velocity(at: body.position, time: time)
        let drag = (air - body.velocity) / configuration.airDragTime
        let offset = attractor - body.position
        let reach = simd_length(offset) / configuration.attractionFalloff
        let pull = configuration.attraction * offset / (1 + reach * reach).squareRoot()

        guard body.isContained else {
            return drag + pull
        }

        let content = layout.contentRect
        let inset = SIMD2<Float>(repeating: body.radius + configuration.boundaryMargin)
        let below = simd_max(content.minimum + inset - body.position, .zero)
        let above = simd_max(body.position - (content.maximum - inset), .zero)

        return drag + pull + configuration.boundarySpring * (below - above)
    }

    /// Pulls the last bubble to the center of the content, without overshoot.
    private func finaleAcceleration(of body: BubbleBody) -> SIMD2<Float> {
        criticallyDamped(
            from: body.position,
            to: layout.contentRect.center,
            velocity: body.velocity,
            response: configuration.finaleResponse
        )
    }

    /// Pulls the free seed back to its rest point, without overshoot.
    private func seedAcceleration(of body: BubbleBody) -> SIMD2<Float> {
        criticallyDamped(
            from: body.position,
            to: layout.seedRest,
            velocity: body.velocity,
            response: configuration.seedReturnResponse
        )
    }

    /// Acceleration of a critically damped spring towards `target`, in pt/s².
    ///
    /// - Parameter response: Period in seconds of the undamped spring; the motion settles in about
    ///   this time.
    private func criticallyDamped(
        from position: SIMD2<Float>,
        to target: SIMD2<Float>,
        velocity: SIMD2<Float>,
        response: Float
    ) -> SIMD2<Float> {
        let frequency = 2 * Float.pi / response

        return frequency * frequency * (target - position) - 2 * frequency * velocity
    }

    /// Clamps the speed to ``SimulationConfiguration/maximumSpeed``, keeping the direction.
    private func limitedSpeed(_ velocity: SIMD2<Float>) -> SIMD2<Float> {
        let speed = simd_length(velocity)

        guard speed > configuration.maximumSpeed else {
            return velocity
        }

        return velocity * (configuration.maximumSpeed / speed)
    }

    /// Pushes two overlapping bubbles apart along the line between their centers.
    ///
    /// The overlap is measured on the deformed outlines. The push is split by inverse area, so the
    /// larger bubble moves less. A new contact faster than the excitation threshold also squashes both.
    ///
    /// - Parameter exchangesVelocity: `true` on the first solver pass only, so contacts are tracked
    ///   and squashes happen once per step.
    private mutating func separate(_ first: Int, _ second: Int, exchangesVelocity: Bool) {
        var a = bodies[first]
        var b = bodies[second]

        let delta = b.position - a.position
        let reach = (a.radius + b.radius) * (1 + configuration.deformationLimit) + configuration.collisionGap
        let distanceSquared = simd_length_squared(delta)

        // Cheap rejection before the stretched outlines are measured.
        guard distanceSquared < reach * reach else {
            if exchangesVelocity {
                setContact(first, second, isTouching: false)
            }

            return
        }

        let distance = distanceSquared.squareRoot()
        // Coincident centers have no direction, so one is derived from the bubble seed.
        let angle = 2 * Float.pi * a.seed
        let normal = distance > Self.coincidence ? delta / distance : SIMD2(cos(angle), sin(angle))
        let minimumDistance = a.radius * DeformationSpring.extent(of: a.shape, along: normal)
            + b.radius * DeformationSpring.extent(of: b.shape, along: normal)
            + configuration.collisionGap

        guard distance < minimumDistance else {
            if exchangesVelocity {
                setContact(first, second, isTouching: false)
            }

            return
        }

        let weight = collisionWeight(a) * collisionWeight(b)

        // Mass is proportional to the area, so large bubbles give way less.
        let inverseA = 1 / max(a.radius * a.radius, 1)
        let inverseB = 1 / max(b.radius * b.radius, 1)
        let shareA = inverseA / (inverseA + inverseB)
        let push = (minimumDistance - distance) * configuration.collisionStiffness * weight

        a.position -= normal * (push * shareA)
        b.position += normal * (push * (1 - shareA))

        let approach = -simd_dot(b.velocity - a.velocity, normal)

        if exchangesVelocity {
            let isNewContact = !isTouching(first, second)
            setContact(first, second, isTouching: true)

            if isNewContact, approach > configuration.collisionExcitationThreshold {
                squash(&a, along: normal, approach: approach * weight)
                squash(&b, along: normal, approach: approach * weight)
            }
        }

        bodies[first] = a
        bodies[second] = b
    }

    /// Whether the pair touched at the previous step.
    private func isTouching(_ first: Int, _ second: Int) -> Bool {
        contacts[first] & (1 << UInt64(second)) != 0
    }

    /// Records in the bit row of `first` whether the pair touches.
    private mutating func setContact(_ first: Int, _ second: Int, isTouching: Bool) {
        let bit: UInt64 = 1 << UInt64(second)
        contacts[first] = isTouching ? contacts[first] | bit : contacts[first] & ~bit
    }

    /// A hard impact squashes the bubble along the contact normal, limited to a small stretch.
    private func squash(_ body: inout BubbleBody, along normal: SIMD2<Float>, approach: Float) {
        let limit = configuration.collisionStretchLimit * body.spring.angularFrequency
        let kick = min(configuration.collisionExcitation * approach / max(body.radius, 1), limit)

        body.deformationVelocity -= kick * DeformationSpring.axis(along: normal)
    }

    /// From 0 to 1: a newborn bubble pushes softly at first, so the burst does not explode.
    private func collisionWeight(_ body: BubbleBody) -> Float {
        guard body.state == .spawning else {
            return 1
        }

        return min(body.stateAge / configuration.spawnCollisionRamp, 1)
    }

    /// Clamps the bubble inside the content rect, loosened by its entry allowance.
    private mutating func contain(_ index: Int) {
        var body = bodies[index]
        let content = layout.contentRect
        let reach = SIMD2<Float>(repeating: body.radius - body.entryAllowance)
        let lower = content.minimum + reach
        let upper = content.maximum - reach
        let clamped = simd_clamp(body.position, lower, simd_max(lower, upper))

        body.position = clamped
        bodies[index] = body
    }

    /// Pushes the bubble out of every exclusion zone, such as the skip button.
    private mutating func exclude(_ index: Int) {
        for zone in layout.exclusions {
            var body = bodies[index]
            let closest = simd_clamp(body.position, zone.minimum, zone.maximum)
            let away = body.position - closest
            let distance = simd_length(away)

            guard distance < body.radius else {
                continue
            }

            let normal: SIMD2<Float>

            if distance > Self.coincidence {
                normal = away / distance
                body.position = closest + normal * body.radius
            }
            else {
                // The center is inside the zone: leave towards the middle of the scene.
                let isTopHalf = zone.center.y < layout.midline
                normal = SIMD2(0, isTopHalf ? 1 : -1)
                body.position.y = isTopHalf ? zone.maximum.y + body.radius : zone.minimum.y - body.radius
            }

            bodies[index] = body
        }
    }
}
