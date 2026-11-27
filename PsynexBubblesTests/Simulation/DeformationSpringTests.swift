//
//  DeformationSpringTests.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd
import Testing
@testable import PsynexBubbles

@Suite("Deformation Spring")
struct DeformationSpringTests {
    private enum TestData {
        static let frequency: Float = 5
        static let dampingRatio: Float = 0.22
        static let timeStep: Float = 1 / 120

        static let spring = DeformationSpring(
            frequency: frequency,
            dampingRatio: dampingRatio,
            timeStep: timeStep
        )
    }

    @Test
    func testWhenSteppingShouldMatchFineNumericalIntegration() {
        // Arrange
        var value = SIMD2<Float>(0.1, -0.05)
        var velocity = SIMD2<Float>(1, 0.5)
        let equilibrium = SIMD2<Float>(0.02, 0)
        let omega = 2 * Double.pi * Double(TestData.frequency)
        var reference = SIMD2<Double>(0.1, -0.05)
        var referenceVelocity = SIMD2<Double>(1, 0.5)
        let fineStep = Double(TestData.timeStep) / 1000

        // Act
        for _ in 0..<60 {
            TestData.spring.step(value: &value, velocity: &velocity, equilibrium: equilibrium)

            for _ in 0..<1000 {
                let offset = reference - SIMD2<Double>(0.02, 0)
                let acceleration = -omega * omega * offset
                    - 2 * Double(TestData.dampingRatio) * omega * referenceVelocity
                referenceVelocity += acceleration * fineStep
                reference += referenceVelocity * fineStep
            }
        }

        // Assert
        #expect(simd_distance(SIMD2<Double>(value), reference) < 0.0005)
    }

    @Test
    func testWhenFreeShouldLoseEnergy() {
        // Arrange
        var value = SIMD2<Float>(0.1, 0)
        var velocity = SIMD2<Float>.zero
        let omega = TestData.spring.angularFrequency
        var energies: [Float] = []

        // Act
        for _ in 0..<240 {
            TestData.spring.step(value: &value, velocity: &velocity, equilibrium: .zero)
            energies.append(simd_length_squared(velocity) + omega * omega * simd_length_squared(value))
        }

        // Assert
        #expect(zip(energies, energies.dropFirst()).allSatisfy { $1 <= $0 * 1.0001 })
        #expect(simd_length(value) < 0.001)
    }

    @Test
    func testWhenRadiusGrowsShouldLowerFrequencyByPowerLaw() {
        // Arrange
        let configuration = SimulationConfiguration.standard

        // Act
        let small = DeformationSpring.frequency(radius: 34, configuration: configuration)
        let large = DeformationSpring.frequency(radius: 45, configuration: configuration)

        // Assert
        #expect(abs(small / large - pow(45 / 34, 1.5)) < 0.001)
    }

    @Test(arguments: [(Float(5), Float(4)), (400, 1.8)])
    func testWhenRadiusIsExtremeShouldClampFrequency(radius: Float, expected: Float) {
        // Arrange
        let configuration = SimulationConfiguration.standard

        // Act
        let frequency = DeformationSpring.frequency(radius: radius, configuration: configuration)

        // Assert
        #expect(frequency == expected)
    }

    @Test
    func testWhenStretchingShouldKeepArea() {
        // Arrange
        let stretch = SIMD2<Float>(0.1, -0.07)

        // Act
        let matrix = DeformationSpring.matrix(stretch)

        // Assert
        #expect(abs(matrix.x * matrix.z - matrix.y * matrix.y - 1) < 0.0001)
    }

    @Test
    func testWhenStretchIsLargeShouldStayBelowLimit() {
        // Arrange
        let stretch = SIMD2<Float>(3, -4)

        // Act
        let limited = DeformationSpring.limited(stretch, to: 0.15)

        // Assert
        #expect(simd_length(limited) <= 0.15 + 0.0001)
        #expect(simd_dot(simd_normalize(limited), simd_normalize(stretch)) > 0.999)
    }
}
