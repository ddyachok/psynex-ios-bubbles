//
//  MotionService.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import CoreMotion

/// Pull model: updates run without a handler and the frame loop reads the freshest sample.
/// A handler would be inferred as main-actor isolated and trap on the motion queue.
final class MotionService: MotionServiceProtocol {
    // MARK: - Nested Types

    private enum Constants {
        /// Seconds between motion samples (60 Hz). Tilt is smoothed over a quarter of a second, so a
        /// faster rate would cost power without changing the picture.
        static let updateInterval: TimeInterval = 1 / 60
    }

    // MARK: - Properties(public)

    /// Unit gravity in device axes from the latest sample, or `nil` before the first one arrives.
    var gravity: SIMD3<Float>? {
        guard let gravity = manager.deviceMotion?.gravity else {
            return nil
        }

        return SIMD3(Float(gravity.x), Float(gravity.y), Float(gravity.z))
    }

    // MARK: - Properties(private)

    private let manager = CMMotionManager()

    /// `true` when the user or a policy denied motion access. Before iOS 27.2 there is no status, so
    /// access counts as allowed.
    private var isAccessBlocked: Bool {
        // The motion authorization status first appeared in iOS 27.2.
        guard #available(iOS 27.2, *) else {
            return false
        }

        let status = CMMotionManager.authorizationStatus

        return status == .denied || status == .restricted
    }

    // MARK: - Methods(public)

    /// Starts device motion updates unless motion is unavailable, already running or blocked.
    func start() {
        guard manager.isDeviceMotionAvailable else {
            return
        }

        guard !manager.isDeviceMotionActive else {
            return
        }

        guard !isAccessBlocked else {
            return
        }

        manager.deviceMotionUpdateInterval = Constants.updateInterval
        manager.startDeviceMotionUpdates()
    }

    /// Stops device motion updates if they are running.
    func stop() {
        guard manager.isDeviceMotionActive else {
            return
        }

        manager.stopDeviceMotionUpdates()
    }
}
