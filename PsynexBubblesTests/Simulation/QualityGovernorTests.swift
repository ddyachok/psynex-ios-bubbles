//
//  QualityGovernorTests.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import Testing
@testable import PsynexBubbles

@Suite("Quality Governor")
struct QualityGovernorTests {
    private enum TestData {
        static func conditions(
            _ thermal: DeviceConditions.Thermal = .nominal,
            lowPower: Bool = false
        ) -> DeviceConditions {
            DeviceConditions(thermal: thermal, isLowPowerModeEnabled: lowPower)
        }
    }

    @Test(arguments: [
        (DeviceConditions.Thermal.nominal, false, QualityTier.full),
        (.fair, false, .full),
        (.serious, false, .reduced),
        (.critical, false, .minimal),
        (.nominal, true, .reduced),
        (.critical, true, .minimal)
    ])
    func testWhenConditionsGivenShouldPickTier(
        thermal: DeviceConditions.Thermal,
        lowPower: Bool,
        expected: QualityTier
    ) {
        // Arrange
        var sut = QualityGovernor()

        // Act
        let tier = sut.update(TestData.conditions(thermal, lowPower: lowPower), at: 0)

        // Assert
        #expect(tier == expected)
    }

    @Test
    func testWhenRecoveringShouldWaitForStablePeriod() {
        // Arrange
        var sut = QualityGovernor()
        sut.update(TestData.conditions(.serious), at: 0)

        // Act
        let early = [1, 5, 10.9].map { sut.update(TestData.conditions(), at: $0) }
        let late = sut.update(TestData.conditions(), at: 11)

        // Assert
        #expect(early == [.reduced, .reduced, .reduced])
        #expect(late == .full)
    }

    @Test
    func testWhenDegradingAgainShouldRestartRecovery() {
        // Arrange
        var sut = QualityGovernor()
        sut.update(TestData.conditions(.serious), at: 0)
        sut.update(TestData.conditions(), at: 1)
        sut.update(TestData.conditions(.serious), at: 8)

        // Act
        sut.update(TestData.conditions(), at: 9)
        let tier = sut.update(TestData.conditions(), at: 12)

        // Assert
        #expect(tier == .reduced)
    }

    @Test(arguments: [(30, 30, 18, 11), (23, 23, 14, 8), (20, 20, 12, 8), (40, 40, 24, 14)])
    func testWhenTierChangesShouldScaleBudget(initial: Int, full: Int, reduced: Int, minimal: Int) {
        // Arrange
        let tiers: [QualityTier] = [.full, .reduced, .minimal]

        // Act
        let budgets = tiers.map { $0.budget(initialCount: initial) }

        // Assert
        #expect(budgets == [full, reduced, minimal])
    }
}
