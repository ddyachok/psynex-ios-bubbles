//
//  ReviewerOverrides.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// Switches of the reviewer panel. Kept in memory only.
struct ReviewerOverrides: Equatable {
    /// Shows the performance HUD and turns on frame statistics, which cost a little per frame.
    var isPerformanceOverlayShown = false
    /// `nil` follows the device.
    var thermal: DeviceConditions.Thermal?
    /// Simulates Low Power Mode; `nil` follows the device.
    var isLowPowerModeEnabled: Bool?
    /// How the film layer finds each pixel's bubble, to compare S3, S1 and S2.
    var filmStrategy = FilmStrategy.indexed
    /// Where the film colour comes from.
    var filmModel = FilmModel.lookupTable
    /// Forces the still or the interactive mode; `nil` follows the accessibility settings.
    var presentation: PresentationMode?
    /// Forces the matte look on or off; `nil` follows Reduce Transparency.
    var isMatte: Bool?
    /// Replaces device gravity with ``virtualTilt``, for the Simulator, which has no motion sensors.
    var isVirtualTiltOn = false
    /// Joystick position in -1...1 on both axes.
    var virtualTilt = SIMD2<Float>.zero
}
