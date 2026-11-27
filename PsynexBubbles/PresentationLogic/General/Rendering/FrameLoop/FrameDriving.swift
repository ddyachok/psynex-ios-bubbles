//
//  FrameDriving.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// Timing of one display frame.
nonisolated struct FrameTick: Equatable, Sendable {
    /// Time the frame is expected on screen, in seconds.
    var timestamp: Double
    /// Time between two frames at the current rate, in seconds.
    var interval: Double
    /// How long the main thread stayed busy after the previous tick, drawing included, in seconds.
    ///
    /// `nil` when the driver cannot tell, for example on the first tick.
    var work: Double?
}

/// How fast the scene needs to redraw.
nonisolated enum FramePace: Equatable, Sendable {
    // MARK: - Nested Types

    /// Gesture, burst, pop or noticeable tilt.
    case interactive

    /// Calm floating.
    case drifting

    /// Nobody has touched the phone for a while.
    case idle

    private enum Constants {
        /// Seconds without activity before the pace drops to drifting.
        static let driftingDelay: Double = 2
        /// Seconds without activity before the pace drops to idle.
        static let idleDelay: Double = 20
    }

    // MARK: - Methods(static)

    /// Picks the pace from the time since the last activity: interactive under 2 seconds,
    /// drifting under 20 seconds, idle after that.
    ///
    /// - Parameter secondsSinceActivity: Seconds since the last gesture, pop or tilt.
    static func pace(secondsSinceActivity: Double) -> Self {
        if secondsSinceActivity >= Constants.idleDelay {
            return .idle
        }

        return secondsSinceActivity >= Constants.driftingDelay ? .drifting : .interactive
    }
}

/// A source of display frames that the view model advances the simulation on.
///
/// ``DisplayLinkDriver`` is the production implementation; tests can drive frames by hand.
protocol FrameDriving: AnyObject {
    // MARK: - Properties(public)

    /// Called once per frame with that frame's timing.
    var onFrame: FrameTickAction? { get set }

    // MARK: - Methods(public)

    /// Starts delivering frames.
    func start()
    /// Stops delivering frames.
    func stop()
    /// Requests the frame rate range that fits how much is happening on screen.
    func setPace(_ pace: FramePace)

    /// Highest rate the quality tier allows, in hertz.
    func setFrameRateCeiling(_ ceiling: Int)
}
