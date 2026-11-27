//
//  AmbientFieldParametersTests.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 27.11.2026.
//

import simd
import Testing
@testable import PsynexBubbles

@Suite("Ambient field parameters")
struct AmbientFieldParametersTests {
    private enum TestData {
        static let size = SIMD2<Float>(402, 874)
        static let origin = SIMD2<Float>(201, 700)
        /// Seconds; the bloom has long settled.
        static let settledTime: Float = 10
        /// Offsets of the values inside one field's stride.
        static let centre = 0
        static let falloff = 2
        static let weight = 3
        static let hue = 4
    }

    @Test
    func testWhenPackingShouldFillOneStridePerField() {
        // Act
        let sut = AmbientFieldParameters.values(elapsed: TestData.settledTime, size: TestData.size, origin: TestData.origin, isDark: false)

        // Assert
        #expect(sut.count == AmbientFieldParameters.stride * AmbientFieldParameters.fieldCount)
    }

    @Test
    func testWhenOpeningStartsShouldKeepFieldsInvisibleAtTheSeed() {
        // Act
        let sut = AmbientFieldParameters.values(elapsed: 0, size: TestData.size, origin: TestData.origin, isDark: false)

        // Assert
        for field in 0..<AmbientFieldParameters.fieldCount {
            let start = field * AmbientFieldParameters.stride

            #expect(sut[start + TestData.weight] == 0)
            #expect(SIMD2(sut[start + TestData.centre], sut[start + TestData.centre + 1]) == TestData.origin)
        }
    }

    @Test
    func testWhenSettledShouldKeepFieldsOnScreenAndVisible() {
        // Act
        let sut = AmbientFieldParameters.values(elapsed: TestData.settledTime, size: TestData.size, origin: TestData.origin, isDark: false)

        // Assert
        for field in 0..<AmbientFieldParameters.fieldCount {
            let start = field * AmbientFieldParameters.stride
            let centre = SIMD2(sut[start + TestData.centre], sut[start + TestData.centre + 1])

            #expect(centre.x > -TestData.size.x * 0.2 && centre.x < TestData.size.x * 1.2)
            #expect(centre.y > 0 && centre.y < TestData.size.y * 1.2)
            #expect(sut[start + TestData.weight] > 0.05 && sut[start + TestData.weight] < 0.2)
            #expect(sut[start + TestData.falloff] > 0 && sut[start + TestData.falloff].isFinite)
            #expect(sut[start + TestData.hue] >= 0 && sut[start + TestData.hue] <= 1)
        }
    }

    @Test
    func testWhenDarkShouldStrengthenFields() {
        // Act
        let light = AmbientFieldParameters.values(elapsed: TestData.settledTime, size: TestData.size, origin: TestData.origin, isDark: false)
        let dark = AmbientFieldParameters.values(elapsed: TestData.settledTime, size: TestData.size, origin: TestData.origin, isDark: true)

        // Assert
        #expect(dark[TestData.weight] > light[TestData.weight])
    }
}
