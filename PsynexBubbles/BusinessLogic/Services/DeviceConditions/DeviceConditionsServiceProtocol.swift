//
//  DeviceConditionsServiceProtocol.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// Heat and Low Power Mode, as a stream that starts with the current state.
nonisolated protocol DeviceConditionsServiceProtocol: Sendable {
    /// A stream that yields the current conditions at once, then again on every thermal or power change.
    ///
    /// The stream keeps only the newest value, so a slow consumer always acts on the latest state.
    func conditions() -> AsyncStream<DeviceConditions>
}
