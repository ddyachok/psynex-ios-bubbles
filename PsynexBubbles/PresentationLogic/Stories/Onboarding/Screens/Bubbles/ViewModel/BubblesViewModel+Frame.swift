//
//  BubblesViewModel+Frame.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import os
import simd

extension BubblesViewModel {
    // MARK: - Nested Types

    private enum FrameConstants {
        /// Tilt change per frame that counts as the phone being moved.
        static let tiltActivity: Float = 0.6
        /// Seconds the scene stays at 60 Hz once frames got stuck waiting for drawing surfaces.
        /// Dropping the rate drains the surface queue; coming back to 120 Hz is a new chance to recover.
        static let pacingHold: Double = 10
    }

    // MARK: - Methods(public)

    /// One frame: motion, physics, snapshot for drawing, then events.
    ///
    /// The frame duration is measured between timestamps rather than taken from the tick,
    /// so a dropped frame advances the simulation by its real length. The simulation turns it
    /// into fixed steps and interpolates the snapshot, after Glenn Fiedler's
    /// [Fix Your Timestep!](https://gafferongames.com/post/fix_your_timestep/).
    /// Does nothing before the first layout.
    func advance(to tick: FrameTick) {
        guard mode == .interactive else {
            return
        }

        guard simulation != nil else {
            return
        }

        guard let layout else {
            return
        }

        let frameState = signposter.beginInterval("Frame")
        defer { signposter.endInterval("Frame", frameState) }

        let duration = lastTimestamp.map { previous in
            tick.timestamp - previous
        } ?? tick.interval
        lastTimestamp = tick.timestamp
        clock += duration

        // The governor recovers only after a stable period, so it needs the passing time.
        if qualityTier < .full {
            updateQuality()
        }

        let tilt = tilt(duration: Float(duration), sceneSize: layout.size)
        var events = SimulationEvents()

        let stepState = signposter.beginInterval("SimStep")
        let stepCost = ContinuousClock().measure {
            let input = SimulationInput(
                attractorOffset: tilt.offset,
                drain: FilmParameters.drainage(light: tilt.light)
            )
            events = simulation?.advance(by: Float(duration), input: input) ?? []
        }
        signposter.endInterval("SimStep", stepState)

        writeFrame()
        // Reduce Highlighting Effects keeps the highlight in place instead of following the tilt.
        frame.light = accessibility.isReduceHighlightingOn ? .zero : tilt.light

        if !events.isEmpty {
            markActivity()
            send(.simulationReported(events))
        }

        if phase == .returning, isSeedAtRest() {
            send(.seedCameToRest)
        }

        // The one loud beat of the opening, in step with the ripple of the background.
        if let introStart, clock - introStart >= IntroTimeline.settle {
            self.introStart = nil
            dependencies.feedback.send(.settle)
        }

        if isSeedEntering, isSeedAtRest() {
            isSeedEntering = false
            isHintVisible = true
        }

        updatePacing(tick)
        updatePace(duration: duration, tiltOffset: tilt.offset)
        record(duration: duration, target: tick.interval, stepCost: stepCost)
    }

    // MARK: - Methods(private)

    private func tilt(duration: Float, sceneSize: SIMD2<Float>) -> TiltMapper.Output {
        guard overrides.isVirtualTiltOn else {
            return tiltMapper.update(gravity: dependencies.motion.gravity, dt: duration, sceneSize: sceneSize)
        }

        return TiltMapper.virtual(overrides.virtualTilt, sceneSize: sceneSize)
    }

    /// Holds 60 Hz for a while when the frames get stuck waiting for drawing surfaces.
    private func updatePacing(_ tick: FrameTick) {
        if let work = tick.work, pacingMonitor.record(work: work, interval: tick.interval) {
            signposter.emitEvent("PacingHold")
            pacingHoldEnd = clock + FrameConstants.pacingHold
            applyFrameRateCeiling()
            return
        }

        guard let pacingHoldEnd, clock >= pacingHoldEnd else {
            return
        }

        self.pacingHoldEnd = nil
        applyFrameRateCeiling()
    }

    private func updatePace(duration: Double, tiltOffset: SIMD2<Float>) {
        let isTilting = simd_distance(tiltOffset, lastTiltOffset) > FrameConstants.tiltActivity
        lastTiltOffset = tiltOffset

        if isTilting || phase == .dragging || phase == .returning || phase == .bursting {
            secondsSinceActivity = 0
        }
        else {
            secondsSinceActivity += duration
        }

        dependencies.frameDriver.setPace(FramePace.pace(secondsSinceActivity: secondsSinceActivity))
    }

    private func record(duration: Double, target: Double, stepCost: Duration) {
        guard overrides.isPerformanceOverlayShown else {
            if readout != nil {
                readout = nil
            }

            return
        }

        let sample = meter.record(
            frameDuration: duration,
            targetDuration: target,
            stepCost: stepCost,
            bubbles: frame.count
        )
        .map {
            var readout = $0
            readout.tier = qualityTier

            return readout
        }

        if let sample {
            readout = sample
        }
    }
}
