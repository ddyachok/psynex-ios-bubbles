//
//  PerformanceTests.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import Testing
@testable import PsynexBubbles

/// Timing budgets hold for optimised code only; a Debug build is many times slower.
private let isOptimizedBuild: Bool = {
    #if DEBUG
    false
    #else
    true
    #endif
}()

@Suite("Performance", .serialized, .enabled(if: isOptimizedBuild, "Timing budgets apply to optimised builds"))
struct PerformanceTests {
    private enum TestData {
        static let stepLimit = Duration.microseconds(100)
        static let tableLimit = Duration.milliseconds(20)
    }

    @Test
    func testWhenSteppingFullSceneShouldStayWithinBudget() {
        // Arrange
        let layout = SimulationFactory.layout(size: .init(600, 1200))
        var sut = SimulationFactory.seeded(layout: layout)
        sut.beginBurst(releaseVelocity: .zero)
        let steps = 10_000

        // Act
        let elapsed = ContinuousClock().measure {
            for _ in 0..<steps {
                _ = sut.advance(by: sut.configuration.timeStep, input: SimulationInput())
            }
        }

        // Assert
        print("MEASURE step of \(sut.count) bubbles: \(elapsed / steps)")
        // The largest scene holds one bubble per person.
        #expect(sut.count == Person.catalog.count)
        #expect(elapsed / steps < TestData.stepLimit)
    }

    @Test
    func testWhenBuildingFilmTableShouldStayWithinBudget() {
        // Arrange
        var count = 0

        // Act
        let elapsed = ContinuousClock().measure {
            count = ThinFilmTable().texels.count
        }

        // Assert
        print("MEASURE thin film table: \(elapsed)")
        #expect(count > 0)
        #expect(elapsed < TestData.tableLimit)
    }
}
