//
//  BurstEmitterTests.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd
import Testing
@testable import PsynexBubbles

@Suite("Burst Emitter")
struct BurstEmitterTests {
    @Test(arguments: [20, 30, 40])
    func testWhenEmittingShouldOrderDelaysWithinDuration(count: Int) {
        // Arrange
        var generator = SeededGenerator(seed: 1)

        // Act
        let delays = (0..<count).map {
            BurstEmitter.shot(index: $0, count: count, releaseVelocity: .zero, generator: &generator).delay
        }

        // Assert
        #expect(delays.first == 0)
        #expect(delays == delays.sorted())
        #expect(Set(delays).count == count)
        #expect(delays.allSatisfy { $0 < 0.45 })
        #expect(delays[count / 2] < 0.45 / 2)
    }

    @Test(arguments: [20, 30, 40], [Float(0), 5000])
    func testWhenEmittingShouldStayInsideUpwardFan(count: Int, swipe: Float) {
        // Arrange
        var generator = SeededGenerator(seed: 2)

        // Act
        let shots = (0..<count).map {
            BurstEmitter.shot(index: $0, count: count, releaseVelocity: SIMD2(0, -swipe), generator: &generator)
        }

        // Assert
        for (index, shot) in shots.enumerated() {
            let angle = atan2(shot.velocity.y, shot.velocity.x) * 180 / .pi
            #expect((-160.01...(-19.99)).contains(angle))
            #expect((899.9...1500.1).contains(simd_length(shot.velocity)))
            #expect(index.isMultiple(of: 2) ? shot.velocity.x <= 0.001 : shot.velocity.x >= -0.001)
        }
    }
}
