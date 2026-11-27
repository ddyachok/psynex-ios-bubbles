//
//  FramePacingMonitorTests.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 27.11.2026.
//

import Testing
@testable import PsynexBubbles

@Suite("Frame Pacing Monitor")
struct FramePacingMonitorTests {
    private enum TestData {
        static let fast = 1.0 / 120
        static let slow = 1.0 / 60
        static let stuckWork = 0.0086
        static let normalWork = 0.0034

        /// Feeds `count` frames and tells whether any of them reported stuck pacing.
        static func feed(_ sut: inout FramePacingMonitor, count: Int, work: Double, interval: Double = fast) -> Bool {
            (0..<count).map { _ in
                sut.record(work: work, interval: interval)
            }
            .contains(true)
        }
    }

    @Test
    func testWhenEightBusyFramesAt120HzShouldReportStuck() {
        // Arrange
        var sut = FramePacingMonitor()

        // Act
        let isStuck = TestData.feed(&sut, count: 8, work: TestData.stuckWork)

        // Assert
        #expect(isStuck)
    }

    @Test
    func testWhenSevenBusyFramesShouldNotReportStuck() {
        // Arrange
        var sut = FramePacingMonitor()

        // Act
        let isStuck = TestData.feed(&sut, count: 7, work: TestData.stuckWork)

        // Assert
        #expect(!isStuck)
    }

    @Test
    func testWhenNormalFrameBreaksTheRunShouldStartCountingAgain() {
        // Arrange
        var sut = FramePacingMonitor()
        _ = TestData.feed(&sut, count: 7, work: TestData.stuckWork)

        // Act
        _ = TestData.feed(&sut, count: 1, work: TestData.normalWork)
        let isStuck = TestData.feed(&sut, count: 7, work: TestData.stuckWork)

        // Assert
        #expect(!isStuck)
    }

    @Test
    func testWhenBusyAt60HzShouldNotReportStuck() {
        // Arrange
        var sut = FramePacingMonitor()

        // Act
        let isStuck = TestData.feed(&sut, count: 20, work: TestData.stuckWork, interval: TestData.slow)

        // Assert
        #expect(!isStuck)
    }
}
