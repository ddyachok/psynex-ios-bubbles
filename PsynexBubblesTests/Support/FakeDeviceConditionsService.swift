//
//  FakeDeviceConditionsService.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 26.11.2026.
//

@testable import PsynexBubbles

final class FakeDeviceConditionsService: DeviceConditionsServiceProtocol {
    let stream: AsyncStream<DeviceConditions>
    let continuation: AsyncStream<DeviceConditions>.Continuation

    init() {
        (stream, continuation) = AsyncStream.makeStream(of: DeviceConditions.self)
    }

    nonisolated func conditions() -> AsyncStream<DeviceConditions> {
        stream
    }
}
