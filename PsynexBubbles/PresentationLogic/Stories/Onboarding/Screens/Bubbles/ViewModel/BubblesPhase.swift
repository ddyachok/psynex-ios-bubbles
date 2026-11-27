//
//  BubblesPhase.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

/// Steps of the bubble scene.
///
/// The flow is `idle` → `dragging` → `bursting` → `floating` → `lastOne`. A release below
/// the midline goes `dragging` → `returning` → `idle` instead, and a replay sends any
/// phase back to `idle`. Only ``BubblesViewModel/send(_:)`` changes the phase.
enum BubblesPhase: Equatable {
    /// The seed rests at the bottom.
    case idle
    /// The user holds the seed and pulls it up; crossing the midline plays a threshold tick.
    case dragging
    /// The seed was released too low and travels back.
    case returning
    /// The seed was released above the midline and splits into the bubbles; ends when the burst settles.
    case bursting
    /// The bubbles drift, collide and follow the tilt; each tap pops one.
    case floating
    /// One bubble is left and serves as the start button.
    case lastOne
}

/// Everything that can move the scene to another phase.
enum BubblesAction {
    /// A finger went down at a point in screen space, in points (pt): grabs the seed or pops a bubble.
    case touchBegan(SIMD2<Float>)
    /// The finger moved; velocity in points per second. Only drags the seed.
    case touchMoved(SIMD2<Float>, velocity: SIMD2<Float>)
    /// The finger lifted or the gesture was cancelled; velocity in points per second.
    case touchEnded(velocity: SIMD2<Float>)
    /// The returning seed reached its rest position.
    case seedCameToRest
    /// The simulation finished the burst or left one bubble.
    case simulationReported(SimulationEvents)
    /// Play the scene again from the seed.
    case replay
}
