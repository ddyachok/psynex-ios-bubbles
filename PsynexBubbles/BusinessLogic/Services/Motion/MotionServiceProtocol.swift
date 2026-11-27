//
//  MotionServiceProtocol.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// Gravity of the device, read once per frame.
protocol MotionServiceProtocol: AnyObject {
    // MARK: - Properties(public)

    /// Unit gravity in device axes, or `nil` while motion is unavailable.
    var gravity: SIMD3<Float>? { get }

    // MARK: - Methods(public)

    /// Starts device motion updates. Does nothing when motion is unavailable, already running or not
    /// authorized.
    func start()
    /// Stops device motion updates, for example while the scene is off screen, to save power.
    func stop()
}
