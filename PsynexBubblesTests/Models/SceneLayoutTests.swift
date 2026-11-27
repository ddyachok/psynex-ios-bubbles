//
//  SceneLayoutTests.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 27.11.2026.
//

import Testing
@testable import PsynexBubbles

@Suite("Scene Layout")
struct SceneLayoutTests {
    private enum TestData {
        static let layout = SimulationFactory.layout()

        /// A seed position lifted this many points above its rest.
        static func lifted(by points: Float) -> SIMD2<Float> {
            SIMD2(layout.seedRest.x, layout.seedRest.y - points)
        }
    }

    @Test(arguments: [
        (Float(320), Float(0), true),
        (Float(150), Float(-1200), true),
        (Float(150), Float(-400), false),
        (Float(60), Float(-2000), false),
        (Float(150), Float(1200), false)
    ])
    func testOpensSeedWhenReleasedShouldNeedMidlineOrFlick(lift: Float, verticalSpeed: Float, expected: Bool) {
        // Arrange
        let position = TestData.lifted(by: lift)

        // Act
        let opens = TestData.layout.opensSeed(releasedAt: position, velocity: SIMD2(0, verticalSpeed))

        // Assert
        #expect(opens == expected)
    }
}
