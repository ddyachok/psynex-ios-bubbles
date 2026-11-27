//
//  BubbleSimulation+Deformation.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd

nonisolated extension BubbleSimulation {
    // MARK: - Methods(public)

    /// Advances the wobble of every visible bubble by one step and updates its drawn shape.
    ///
    /// The spring is rebuilt only when the radius has changed noticeably, because its coefficients
    /// depend on the radius.
    mutating func updateDeformation() {
        for index in 0..<count where bodies[index].isVisible {
            var body = bodies[index]

            if abs(body.radius - body.springRadius) > configuration.springRebuildRadiusChange {
                body.springRadius = body.radius
                body.spring = DeformationSpring(
                    frequency: DeformationSpring.frequency(radius: body.radius, configuration: configuration),
                    dampingRatio: configuration.deformationDampingRatio,
                    timeStep: configuration.timeStep
                )
            }

            let equilibrium = equilibriumStretch(of: body)
            body.spring.step(value: &body.deformation, velocity: &body.deformationVelocity, equilibrium: equilibrium)
            body.shape = DeformationSpring.matrix(
                DeformationSpring.limited(body.deformation, to: configuration.deformationLimit)
            )
            bodies[index] = body
        }
    }

    /// Flattens a bubble along its acceleration, like a drop moving through air.
    ///
    /// The target is the static deflection of the wobble spring, `a / (ω² R)`, low-passed so it
    /// follows the motion and not each step.
    func applyAccelerationStretch(_ acceleration: SIMD2<Float>, to body: inout BubbleBody) {
        let magnitude = simd_length(acceleration)
        let frequency = body.spring.angularFrequency

        guard magnitude > 0 else {
            return
        }

        guard frequency > 0 else {
            return
        }

        guard body.radius > 0 else {
            return
        }

        let stretch = min(
            configuration.accelerationExcitation * magnitude / (frequency * frequency * body.radius),
            configuration.accelerationExcitationLimit
        )

        let target = -stretch * DeformationSpring.axis(along: acceleration)
        let share = 1 - exp(-configuration.timeStep / configuration.accelerationStretchTime)
        body.stretchEquilibrium += (target - body.stretchEquilibrium) * share
    }

    // MARK: - Methods(private)

    /// Rest shape the wobble springs towards in this step.
    private func equilibriumStretch(of body: BubbleBody) -> SIMD2<Float> {
        // The seed stretches along its motion, dragged or rising, and rebounds once when it stops.
        guard body.state == .seed else {
            return body.stretchEquilibrium
        }

        let share = min(simd_length(body.velocity) / configuration.dragStretchSpeed, 1)

        return configuration.dragStretch * share * DeformationSpring.axis(along: body.velocity)
    }
}
