//
//  BubbleFrame.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd

/// One bubble as the renderer sees it.
nonisolated struct BubbleSprite: Equatable, Sendable {
    // MARK: - Nested Types

    /// What the bubble shows, which picks how it is drawn.
    enum Kind: Equatable, Sendable {
        /// The bubble the user drags up to open the scene.
        case seed
        /// A bubble with a face inside.
        case person
    }

    // MARK: - Properties(public)

    /// Index in the simulation, stable for the bubble's life, so the view can key state to it.
    var id = BubbleID(rawValue: 0)
    /// What the bubble shows.
    var kind = Kind.person
    /// Center in scene points, interpolated between physics steps.
    var center = SIMD2<Float>.zero
    /// Radius in points, before deformation.
    var radius: Float = 0
    /// From 0 to 1; ramps while the bubble spawns or retires.
    var opacity: Float = 0

    /// Stable per-bubble random value in 0..<1.
    var seed: Float = 0

    /// Components `(a, b)` of the traceless stretch tensor `[[a, b], [b, -a]]`.
    var deformation = SIMD2<Float>.zero

    /// Seconds since the pop started, or `nil` while the bubble is whole.
    var popAge: Float?

    /// Touch point of the pop in bubble radii from the center.
    var popOrigin = SIMD2<Float>.zero

    /// The bubble that turns into the start button.
    var isLast = false
}

/// Snapshot of the scene for one display frame. Inline storage, no heap.
nonisolated struct BubbleFrame: Sendable {
    // MARK: - Properties(public)

    /// Simulation time in seconds; animates the film and the shader.
    var time: Float = 0

    /// Seconds since one bubble was left, zero before that.
    var finaleAge: Float = 0

    /// Smoothed tilt that moves the highlights.
    ///
    /// Roughly -1...1 in screen axes.
    var light = SIMD2<Float>.zero

    /// Inline storage: the generic size must be a literal and equals `BubbleSimulation.capacity`.
    private(set) var sprites = InlineArray<40, BubbleSprite>(repeating: BubbleSprite())

    /// Number of valid sprites at the front of ``sprites``.
    private(set) var count = 0

    /// Film thickness grids of the sprites, in sprite order, `FilmPatch.count` values each.
    private(set) var thickness: [Float] = []

    /// The simulation's film version the grids were copied at; -1 before the first copy.
    private var filmVersion = -1
    /// The visible bubbles the grids were copied for, one bit per simulation index.
    private var filmVisible: UInt64 = 0

    // MARK: - Methods(public)

    /// Empties the sprites for reuse. The film grids stay until ``beginFilms(version:visible:)``.
    mutating func removeAll() {
        count = 0
    }

    /// Whether the film grids must be copied again for this film version and set of visible bubbles.
    func needsFilms(version: Int, visible: UInt64) -> Bool {
        version != filmVersion || visible != filmVisible
    }

    /// Clears the film grids before they are copied again, and records what they will match.
    mutating func beginFilms(version: Int, visible: UInt64) {
        thickness.removeAll(keepingCapacity: true)
        filmVersion = version
        filmVisible = visible
    }

    /// Appends the thickness grid of the sprite added last. Call once per ``append(_:)``, in the same order.
    mutating func appendFilm(_ film: FilmPatch) {
        thickness.append(contentsOf: film.thickness)
    }

    /// Adds a sprite. Sprites beyond the inline capacity of 40 are ignored.
    mutating func append(_ sprite: BubbleSprite) {
        guard count < sprites.count else {
            return
        }
        
        sprites[count] = sprite
        count += 1
    }
}
