//
//  SimulationFactory.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd
@testable import PsynexBubbles

enum SimulationFactory {
    /// The scene of an iPhone 17 with the skip button in the top trailing corner.
    static func layout(
        size: SIMD2<Float> = SIMD2(402, 874),
        safeTop: Float = 62,
        safeBottom: Float = 34
    ) -> SceneLayout {
        let skip = SceneRect(
            minimum: SIMD2(size.x - 140, safeTop),
            maximum: SIMD2(size.x - 16, safeTop + 48)
        )

        return SceneLayout(size: size, safeTop: safeTop, safeBottom: safeBottom, exclusions: [skip])
    }

    static func seeded(layout: SceneLayout = layout(), seed: UInt64 = 7) -> BubbleSimulation {
        var simulation = BubbleSimulation(layout: layout, seed: seed)
        simulation.placeSeed()

        return simulation
    }

    static func burst(seed: UInt64 = 7) -> BubbleSimulation {
        var simulation = seeded(seed: seed)
        simulation.beginBurst(releaseVelocity: SIMD2(0, -1200))

        return simulation
    }
}

extension BubbleSimulation {
    var bodyList: [BubbleBody] {
        (0..<count).map { bodies[$0] }
    }

    /// Deepest overlap between two drawn outlines, measured along the line between centers.
    var largestDrawnOverlap: Float {
        let collidable = bodyList.filter(\.isCollidable)
        var overlap: Float = 0

        for (offset, first) in collidable.enumerated() {
            for second in collidable.dropFirst(offset + 1) {
                let delta = second.position - first.position
                let direction = simd_normalize(delta)
                let reach = first.radius * DeformationSpring.extent(of: first.shape, along: direction)
                    + second.radius * DeformationSpring.extent(of: second.shape, along: direction)
                overlap = max(overlap, reach - simd_length(delta))
            }
        }

        return overlap
    }

    /// Runs the simulation at a display rate and collects the events.
    @discardableResult
    mutating func run(
        seconds: Float,
        frameRate: Float = 120,
        input: SimulationInput = SimulationInput()
    ) -> SimulationEvents {
        var events = SimulationEvents()

        for _ in 0..<Int((seconds * frameRate).rounded()) {
            events.formUnion(advance(by: 1 / frameRate, input: input))
        }

        return events
    }

    /// Pops remaining bubbles until `count` of them are left.
    mutating func popUntil(remaining: Int) {
        for index in 0..<count where remainingCount > remaining && bodies[index].isRemaining {
            _ = pop(BubbleID(rawValue: index), at: bodies[index].position)
        }
    }
}
