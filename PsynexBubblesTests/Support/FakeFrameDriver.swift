//
//  FakeFrameDriver.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 26.11.2026.
//

@testable import PsynexBubbles

@MainActor
final class FakeFrameDriver: FrameDriving {
    var onFrame: ((FrameTick) -> Void)?
    private(set) var isRunning = false
    private(set) var pace = FramePace.interactive
    private(set) var ceiling = 120
    private var timestamp: Double = 100

    func start() {
        isRunning = true
    }

    func stop() {
        isRunning = false
    }

    func setPace(_ pace: FramePace) {
        self.pace = pace
    }

    func setFrameRateCeiling(_ ceiling: Int) {
        self.ceiling = ceiling
    }

    /// Delivers ticks at `rate` hertz while running, each reporting `work` seconds of main-thread work.
    func run(seconds: Double, rate: Double = 60, work: Double? = nil) {
        for _ in 0..<Int(seconds * rate) where isRunning {
            timestamp += 1 / rate
            onFrame?(FrameTick(timestamp: timestamp, interval: 1 / rate, work: work))
        }
    }
}
