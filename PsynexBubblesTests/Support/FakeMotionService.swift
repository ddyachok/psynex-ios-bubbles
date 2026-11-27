//
//  FakeMotionService.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 26.11.2026.
//

@testable import PsynexBubbles

@MainActor
final class FakeMotionService: MotionServiceProtocol {
    var gravity: SIMD3<Float>?
    private(set) var isRunning = false

    func start() {
        isRunning = true
    }

    func stop() {
        isRunning = false
    }
}
