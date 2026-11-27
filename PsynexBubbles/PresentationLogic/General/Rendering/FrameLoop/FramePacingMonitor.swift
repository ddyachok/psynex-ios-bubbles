//
//  FramePacingMonitor.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 27.11.2026.
//

/// Spots the state in which every frame waits for a free drawing surface.
///
/// At 120 Hz the GPU has little spare time once the scene is full. A single frame that misses
/// its refresh leaves the synchronous canvases one surface behind, and from then on the main
/// thread waits inside each commit until a surface comes back, so it stays busy for almost the
/// whole frame. Measured on iPhone 17: about 3.4 ms of work per frame normally, about 8.6 ms
/// in this state. A run of such frames is the signal; single slow frames, such as a pop, are not.
nonisolated struct FramePacingMonitor: Sendable {
    // MARK: - Nested Types

    private enum Constants {
        /// Share of the frame interval the main thread may stay busy before the frame counts as late.
        static let busyShare = 0.85
        /// Late frames in a row that mean the pacing is stuck: about 70 ms at 120 Hz.
        static let lateRun = 8
        /// Seconds. Only fast rates can get stuck; at 60 Hz a frame has room to spare.
        static let fastestSafeInterval = 0.0105
    }

    // MARK: - Properties(private)

    private var lateFrames = 0

    // MARK: - Methods(public)

    /// Feeds one frame and tells whether the pacing has just been found stuck.
    ///
    /// - Parameters:
    ///   - work: Seconds the main thread stayed busy during the previous frame.
    ///   - interval: Seconds between frames at the current rate.
    /// - Returns: `true` once per run of late frames long enough to act on.
    mutating func record(work: Double, interval: Double) -> Bool {
        guard interval < Constants.fastestSafeInterval else {
            lateFrames = 0
            return false
        }

        lateFrames = work > Constants.busyShare * interval ? lateFrames + 1 : 0

        guard lateFrames >= Constants.lateRun else {
            return false
        }

        lateFrames = 0

        return true
    }
}
