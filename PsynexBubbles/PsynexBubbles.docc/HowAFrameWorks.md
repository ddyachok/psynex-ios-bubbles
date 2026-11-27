# How a Frame Works

Follow one display frame from the screen refresh to the pixels, and one touch from the finger to a popped bubble.

## Overview

The scene runs on the main actor. The display link calls the view model once per screen refresh, the view model moves the physics forward and writes a snapshot, and SwiftUI draws that snapshot. Nothing in this loop allocates memory or waits.

## The frame loop

``DisplayLinkDriver`` wraps `CADisplayLink`. On every refresh it sends a ``FrameTick`` with a timestamp to ``BubblesViewModel/advance(to:)``, which does four steps in a fixed order:

1. **Motion.** ``TiltMapper`` smooths the device gravity from ``MotionService`` into two values: how far the attractor at the centre moves, and where the highlight on the film sits.
2. **Physics.** ``BubbleSimulation`` advances by the real time since the last frame.
3. **Snapshot.** The simulation writes a ``BubbleFrame``: one ``BubbleSprite`` per visible bubble plus the film thickness grids.
4. **Feedback.** Simulation events (the burst ended, one bubble left) move the ``BubblesPhase`` state machine, play haptics and sound, and pick the next ``FramePace``.

### Fixed time steps

Physics always steps by exactly 1/120 s, whatever the display does. The real frame time goes into an accumulator; the simulation takes as many fixed steps as fit, keeps the rest, and draws a position interpolated between the last two steps. A dropped frame then advances the bubbles by its real length, and 60 Hz and 120 Hz screens give the same motion. The method is from Glenn Fiedler's [Fix Your Timestep!](https://gafferongames.com/post/fix_your_timestep/).

### One physics step

Each step in ``BubbleSimulation`` applies, in order:

- **Forces.** A pull towards the attractor that stops growing far away, drag towards a slowly turning air flow (``AirFlow``), and a spring at the screen edges.
- **Contact.** Overlapping bubbles are pushed apart by moving their positions, and their velocity is then derived from how far they moved. This position-based contact stays calm where impulse-based contact made resting bubbles jitter.
- **Shape.** Each bubble has a stretch, kept by ``DeformationSpring``. A new contact squeezes it; the spring brings it back, faster for small bubbles than for large ones.
- **Film.** Every fourth step (30 times a second) ``FilmFlow`` moves the film thickness of each bubble.

## Drawing

Three layers draw the snapshot, back to front:

1. ``AmbientBackgroundView`` draws the colour field with a Metal shader on its own clock, so it never redraws with the bubbles.
2. ``BubbleFieldView`` draws every portrait in one `Canvas`, stretched by the bubble's shape.
3. ``FilmOverlayView`` draws the soap film for all bubbles in one shader pass. See <doc:SoapFilm>.

Both `Canvas` layers render synchronously, so the face and its film never fall a frame apart.

## A touch

The screen reports touches to ``BubblesViewModel/touchBegan(at:)``, which turns them into a ``BubblesAction`` for ``BubblesViewModel/send(_:)``. That method is the only place where the phase changes, so every transition can be read and tested in one place.

A touch writes a new snapshot at once instead of waiting for the next tick, so a popped bubble reacts in the same frame. A pop sends ``FeedbackEvent/pop(_:pan:)`` to ``FeedbackEngine``, which plays a sound from ``PopSoundSynthesizer`` panned to where the finger was, together with a haptic.

## Saving power

- ``FramePace`` lowers the refresh rate when nothing moves, and raises it on the next touch or tilt.
- ``QualityGovernor`` watches the thermal state and Low Power Mode. It lowers the ``QualityTier`` at once (fewer bubbles, simpler film, a 60 Hz cap) and raises it only after the device has been calm for a while.
- In the background the frame loop and motion updates stop.

## Topics

### Related

- ``BubblesViewModel``
- ``BubbleSimulation``
- ``BubbleFrame``
- ``DisplayLinkDriver``
