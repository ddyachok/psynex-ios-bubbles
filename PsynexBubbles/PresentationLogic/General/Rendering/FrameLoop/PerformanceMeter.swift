//
//  PerformanceMeter.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// What the performance overlay shows.
nonisolated struct PerformanceReadout: Equatable, Sendable {
    /// Average rate over the recent frames, in hertz.
    var framesPerSecond: Double
    /// Longest recent frame, in seconds.
    var worstFrame: Double
    /// Frames longer than one and a half target frames among the recent ones.
    var longFrames: Int
    /// CPU time the last simulation step took.
    var stepCost: Duration
    /// The rate the display link currently targets, in hertz.
    var refreshRate: Double
    /// Bubbles alive in the scene.
    var bubbles: Int
    /// The quality tier the scene runs at.
    var tier = QualityTier.full
}

/// Statistics over the last 120 frames. Publishes twice a second so the overlay stays cheap.
nonisolated struct PerformanceMeter: Sendable {
    private struct Sample: Sendable {
        var duration: Double = 0
        var isLong = false
    }

    private enum Constants {
        /// Seconds between two readouts.
        static let publishInterval: Double = 0.5
        /// A frame counts as long above this multiple of the target duration.
        static let longFrameFactor = 1.5
    }

    /// One second at 120 Hz. Inline storage needs a literal size.
    private var samples = InlineArray<120, Sample>(repeating: Sample())
    private var count = 0
    private var next = 0
    private var sinceLastPublish: Double = 0

    /// Records one frame in a ring buffer and returns a readout at most twice a second.
    ///
    /// - Parameters:
    ///   - frameDuration: Measured time since the previous frame, in seconds.
    ///   - targetDuration: The display link's frame interval, in seconds.
    ///   - stepCost: CPU time the simulation step took.
    ///   - bubbles: Bubbles alive in the scene.
    /// - Returns: A fresh readout, or `nil` when less than half a second has passed since the last one.
    mutating func record(
        frameDuration: Double,
        targetDuration: Double,
        stepCost: Duration,
        bubbles: Int
    ) -> PerformanceReadout? {
        samples[next] = Sample(
            duration: frameDuration,
            isLong: frameDuration > targetDuration * Constants.longFrameFactor
        )
        next = (next + 1) % samples.count
        count = min(count + 1, samples.count)
        sinceLastPublish += frameDuration

        guard sinceLastPublish >= Constants.publishInterval else {
            return nil
        }

        sinceLastPublish = 0

        var total: Double = 0
        var worst: Double = 0
        var longFrames = 0

        for index in 0..<count {
            total += samples[index].duration
            worst = max(worst, samples[index].duration)
            longFrames += samples[index].isLong ? 1 : 0
        }

        return PerformanceReadout(
            framesPerSecond: total > 0 ? Double(count) / total : 0,
            worstFrame: worst,
            longFrames: longFrames,
            stepCost: stepCost,
            refreshRate: targetDuration > 0 ? 1 / targetDuration : 0,
            bubbles: bubbles
        )
    }
}
