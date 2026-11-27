//
//  TiltMapperTests.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd
import Testing
@testable import PsynexBubbles

@Suite("Tilt Mapper")
struct TiltMapperTests {
    private enum TestData {
        static let size = SIMD2<Float>(402, 874)
        static let held = SIMD3<Float>(0, -0.707, -0.707)
        static let flat = SIMD3<Float>(0, 0, -1)

        /// Feeds one gravity sample for a duration and returns the last output.
        static func settle(_ sut: inout TiltMapper, gravity: SIMD3<Float>?, seconds: Float = 3) -> TiltMapper.Output {
            var output = TiltMapper.Output()

            for _ in 0..<Int(seconds * 60) {
                output = sut.update(gravity: gravity, dt: 1 / 60, sceneSize: size)
            }

            return output
        }
    }

    @Test
    func testWhenPhoneLiesFlatShouldCentre() {
        // Arrange
        var sut = TiltMapper()
        _ = TestData.settle(&sut, gravity: TestData.held)
        _ = TestData.settle(&sut, gravity: simd_normalize(SIMD3(0.4, -0.7, -0.6)))

        // Act
        let output = TestData.settle(&sut, gravity: TestData.flat, seconds: 40)

        // Assert
        #expect(simd_length(output.offset) < 0.5)
    }

    @Test
    func testWhenHeldInReferencePoseShouldNotShift() {
        // Arrange
        var sut = TiltMapper()

        // Act
        let output = TestData.settle(&sut, gravity: TestData.held)

        // Assert
        #expect(simd_length(output.offset) < 0.1)
    }

    @Test
    func testWhenTiltedRightAndUprightShouldShiftRightAndDown() {
        // Arrange
        var sut = TiltMapper()
        _ = TestData.settle(&sut, gravity: TestData.held)

        // Act
        let output = TestData.settle(&sut, gravity: simd_normalize(SIMD3(0.2, -0.9, -0.4)))

        // Assert
        #expect(output.offset.x > 20)
        #expect(output.offset.y > 20)
    }

    @Test
    func testWhenTiltedFarShouldClampOffset() {
        // Arrange
        var sut = TiltMapper()
        _ = TestData.settle(&sut, gravity: TestData.held)

        // Act
        let output = TestData.settle(&sut, gravity: SIMD3(1, 0, 0))

        // Assert
        #expect(abs(output.offset.x - 0.22 * TestData.size.x) < 0.1)
        #expect(output.offset.y <= 0.14 * TestData.size.y + 0.1)
    }

    @Test
    func testWhenTiltIsWithinDeadZoneShouldNotShift() {
        // Arrange
        var sut = TiltMapper()
        _ = TestData.settle(&sut, gravity: TestData.held)

        // Act
        let output = TestData.settle(&sut, gravity: simd_normalize(TestData.held + SIMD3(0.02, 0, 0)))

        // Assert
        #expect(output.offset == .zero)
    }

    @Test
    func testWhenMotionIsUnavailableShouldNotShift() {
        // Arrange
        var sut = TiltMapper()

        // Act
        let output = TestData.settle(&sut, gravity: nil)

        // Assert
        #expect(output == TiltMapper.Output())
    }

    @Test(arguments: [Float(0.5), Float(0.9)])
    func testWhenPitchedBackFromAnyHoldingAngleShouldShiftUp(heldPitch: Float) {
        // Arrange
        var sut = TiltMapper()
        let held = SIMD3<Float>(0, -sin(heldPitch), -cos(heldPitch))
        let tipped = SIMD3<Float>(0, -sin(heldPitch - 0.3), -cos(heldPitch - 0.3))
        _ = TestData.settle(&sut, gravity: held, seconds: 6)

        // Act
        let output = TestData.settle(&sut, gravity: tipped, seconds: 1)

        // Assert
        #expect(output.offset.y < -60)
    }

    @Test
    func testWhenNewHoldingAngleIsKeptShouldRecentre() {
        // Arrange
        var sut = TiltMapper()
        _ = TestData.settle(&sut, gravity: TestData.held, seconds: 6)

        // Act
        let output = TestData.settle(&sut, gravity: simd_normalize(SIMD3(0, -0.9, -0.4)), seconds: 30)

        // Assert
        #expect(abs(output.offset.y) < 1)
    }
}
