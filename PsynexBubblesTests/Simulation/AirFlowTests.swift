//
//  AirFlowTests.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd
import Testing
@testable import PsynexBubbles

@Suite("Air Flow")
struct AirFlowTests {
    @Test
    func testWhenSampledShouldBeDivergenceFree() {
        // Arrange
        var generator = SeededGenerator(seed: 3)
        let sut = AirFlow(width: 402, generator: &generator)
        let step: Float = 0.5

        // Act
        let divergences = stride(from: Float(0), to: 800, by: 73).map { offset in
            let point = SIMD2(offset / 2, offset)
            let alongX = sut.velocity(at: point + SIMD2(step, 0), time: 1).x
                - sut.velocity(at: point - SIMD2(step, 0), time: 1).x
            let alongY = sut.velocity(at: point + SIMD2(0, step), time: 1).y
                - sut.velocity(at: point - SIMD2(0, step), time: 1).y

            return abs(alongX + alongY) / (2 * step)
        }

        // Assert
        #expect(divergences.allSatisfy { $0 < 0.001 })
    }

    @Test
    func testWhenSampledShouldStayGentle() {
        // Arrange
        var generator = SeededGenerator(seed: 4)
        let sut = AirFlow(width: 402, generator: &generator)

        // Act
        let speeds = stride(from: Float(0), to: 2000, by: 11).map {
            simd_length(sut.velocity(at: SIMD2($0.truncatingRemainder(dividingBy: 402), $0), time: $0 / 100))
        }

        // Assert
        #expect((speeds.max() ?? 0) <= 6)
        #expect((speeds.max() ?? 0) > 1.5)
    }

    @Test
    func testWhenBubbleIsFastShouldSlowToAirSpeedWithinASecond() {
        // Arrange
        var simulation = SimulationFactory.burst()
        simulation.run(seconds: 0.1)
        simulation.bodies[0].velocity = SIMD2(1000, 0)
        simulation.count = 1

        // Act
        simulation.run(seconds: 1.5)

        // Assert
        #expect(simd_length(simulation.bodies[0].velocity) < 250)
    }
}
