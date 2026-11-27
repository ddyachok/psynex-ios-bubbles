//
//  DeviceConditionsService.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import Foundation

/// Reads the thermal state and Low Power Mode from `ProcessInfo` and turns their notifications
/// into a stream.
///
/// A stateless value: each call to ``conditions()`` starts its own observation task, which is
/// cancelled when the stream terminates.
nonisolated struct DeviceConditionsService: DeviceConditionsServiceProtocol {
    // MARK: - Properties(static)

    /// A fresh snapshot of `ProcessInfo`. An unknown future thermal state counts as serious, so the
    /// scene errs on the cheap side.
    private static var current: DeviceConditions {
        let info = ProcessInfo.processInfo
        let thermal: DeviceConditions.Thermal = switch info.thermalState {
        case .nominal:
            .nominal

        case .fair:
            .fair

        case .serious:
            .serious

        case .critical:
            .critical
        @unknown default: .serious
        }
        
        return DeviceConditions(
            thermal: thermal,
            isLowPowerModeEnabled: info.isLowPowerModeEnabled
        )
    }

    // MARK: - Methods(public)

    /// Yields the current state first, then one value per `thermalStateDidChange` or
    /// `powerStateDidChange` message.
    func conditions() -> AsyncStream<DeviceConditions> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task {
                continuation.yield(Self.current)
                
                // The messages carry no payload, so each one re-reads the process info.
                await withDiscardingTaskGroup { group in
                    group.addTask {
                        let center = NotificationCenter.default
                        
                        for await _ in center.messages(of: ProcessInfo.processInfo, for: .thermalStateDidChange) {
                            continuation.yield(Self.current)
                        }
                    }
                    
                    group.addTask {
                        let center = NotificationCenter.default
                        
                        for await _ in center.messages(of: ProcessInfo.processInfo, for: .powerStateDidChange) {
                            continuation.yield(Self.current)
                        }
                    }
                }
                
                continuation.finish()
            }
            
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}
