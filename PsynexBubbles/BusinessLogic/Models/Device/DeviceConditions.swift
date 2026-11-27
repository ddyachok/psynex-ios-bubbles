//
//  DeviceConditions.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// Device states that limit what the scene may cost.
nonisolated struct DeviceConditions: Equatable, Sendable {
    // MARK: - Nested Types

    /// Mirror of `ProcessInfo.ThermalState`, so the model needs no Foundation.
    enum Thermal: CaseIterable, Sendable {
        /// No thermal pressure.
        case nominal
        /// Slightly warm; the scene keeps full quality.
        case fair
        /// Hot; the scene drops to ``QualityTier/reduced``.
        case serious
        /// Very hot; the scene drops to ``QualityTier/minimal``.
        case critical
    }

    // MARK: - Properties(public)

    /// Current thermal state of the device.
    var thermal = Thermal.nominal
    /// Whether Low Power Mode is on. Treated like a serious thermal state.
    var isLowPowerModeEnabled = false
}
