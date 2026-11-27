//
//  FilmFlow.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import simd

/// The film thickness of one bubble on a coarse grid over its unit disc, in nanometres.
///
/// The grid covers the square around the disc, row by row from the top left; cells outside the
/// disc are carried along but never seen.
nonisolated struct FilmPatch: Sendable {
    // MARK: - Properties(static)

    /// Cells along one side. The shader reads the same size (`film::fieldSize`).
    static let size = 12
    static let count = size * size

    // MARK: - Properties(public)

    /// Thickness per cell, in nanometres.
    var thickness = [Float](repeating: FilmFlow.meanThickness, count: count)

    /// Film velocity left over from the bubble's own acceleration, in bubble radii per second.
    var slosh = SIMD2<Float>.zero

    /// Bubble velocity at the previous step, to measure its acceleration, in points per second.
    var previousVelocity = SIMD2<Float>.zero
    /// Per-bubble random value in 0..<1, so no two films move alike.
    var seed: Float = 0
}

/// Film flow after Ishida et al. 2020, "A Model for Soap Film Dynamics with Evolving Thickness",
/// reduced to what a phone can afford for 40 bubbles.
///
/// The paper solves the thin-film equations on a mesh and shows that an evolving thickness, not
/// shader noise, gives the drifting bands, the swirls and the thin top of a real bubble. Here the
/// thickness lives on a 12 × 12 grid per bubble and is carried by three flows: gravity drains it
/// downwards (faster where it is thick), a slow divergence-free stirring stands in for surface
/// vortices, and the bubble's acceleration leaves the film sloshing behind it. Volume is kept.
nonisolated enum FilmFlow {
    /// What moves the film of one bubble during a step.
    struct Drive {
        /// Simulation time in seconds; the stirring and convection patterns drift with it.
        var time: Float
        /// Velocity of the bubble in points per second.
        var velocity: SIMD2<Float>
        /// Radius of the bubble in points, to express its motion in bubble radii.
        var radius: Float
        /// Unit direction the film drains in, in screen axes.
        var drain: SIMD2<Float>
    }

    private enum Constants {
        /// Thinner than this a real film ruptures; 15 nm keeps the darkest "black film".
        static let minimumThickness: Float = 15
        /// Above about 1 µm interference colours wash out, so thicker film adds nothing.
        static let maximumThickness: Float = 1000
        /// How much of a change in bubble velocity (in radii per second) the film keeps as slosh.
        static let sloshGain: Float = 0.6
        /// Time constant in seconds of the slosh dying away.
        static let sloshTime: Float = 0.7
        /// Fastest slosh, in radii per second, so a flung bubble does not smear its film.
        static let sloshLimit: Float = 1.2
        /// Share of the neighbour average mixed into each cell per step: smooths grid noise.
        static let diffusion: Float = 0.015
        /// A drained film: thin at the top, thick at the bottom, in nanometres.
        static let drainedTop: Float = 180
        static let drainedBottom: Float = 620
        static let seedRipple: Float = 90
        /// Time for the film to relax towards its convection pattern. Without this source the
        /// advection and diffusion flatten the film within a minute and the colours freeze.
        static let forcingTime: Float = 1.2
    }

    // MARK: - Properties(static)

    /// Average film thickness in nanometres, kept constant: the film only moves, never grows.
    static let meanThickness: Float = 380

    // MARK: - Methods(static)

    /// Resets a patch to a drained film with a little per-bubble variation.
    static func seed(_ patch: inout FilmPatch, seed: Float) {
        patch.seed = seed
        patch.slosh = .zero

        for index in 0..<FilmPatch.count {
            let cell = point(of: index)
            let drained = simd_mix(Constants.drainedTop, Constants.drainedBottom, simd_smoothstep(-1, 1, cell.y))
            let ripple = Constants.seedRipple
                * Wave.seedRippleX.value(at: cell.x, time: 0, seed: seed)
                * Wave.seedRippleY.value(at: cell.y, time: 0, seed: seed)
            patch.thickness[index] = drained + ripple
        }

        patch.thickness.withUnsafeMutableBufferPointer { thickness in
            conserve(thickness)
        }
    }

    /// Moves the film of one bubble by one step: slosh, advection, smoothing, forcing, conservation.
    ///
    /// - Parameters:
    ///   - patch: The film to move, changed in place.
    ///   - scratch: Reused buffer of `FilmPatch.count` values, so a step allocates nothing.
    ///   - dt: Length of the step in seconds.
    ///   - drive: The bubble's motion and the drain direction during the step.
    static func step(_ patch: inout FilmPatch, scratch: inout [Float], dt: Float, drive: Drive) {
        let velocity = drive.velocity
        let radius = drive.radius
        // The film lags behind the bubble: an acceleration to the right leaves it flowing left.
        let change = (velocity - patch.previousVelocity) / max(radius, 1)
        patch.previousVelocity = velocity
        var slosh = patch.slosh * exp(-dt / Constants.sloshTime) - change * Constants.sloshGain
        let sloshSpeed = simd_length(slosh)

        if sloshSpeed > Constants.sloshLimit {
            slosh *= Constants.sloshLimit / sloshSpeed
        }

        patch.slosh = slosh

        let flow = Flow(seed: patch.seed, time: drive.time, slosh: slosh, drain: drive.drain)

        patch.thickness.withUnsafeMutableBufferPointer { thickness in
            scratch.withUnsafeMutableBufferPointer { advected in
                advect(thickness, into: advected, flow: flow, dt: dt)
                diffuse(advected, into: thickness, flow: flow, forcing: dt / Constants.forcingTime)
            }

            conserve(thickness)
        }
    }

    /// Bilinear thickness at a point of the unit disc, in nanometres.
    static func sample(_ thickness: [Float], at position: SIMD2<Float>) -> Float {
        thickness.withUnsafeBufferPointer { thickness in
            sample(thickness, at: position)
        }
    }

    /// Centre of a cell in disc coordinates, from -1 to 1 on both axes.
    static func point(of index: Int) -> SIMD2<Float> {
        let size = Float(FilmPatch.size)
        let column = Float(index % FilmPatch.size)
        let row = Float(index / FilmPatch.size)

        return SIMD2((column + 0.5) / size, (row + 0.5) / size) * 2 - 1
    }

    // MARK: - Methods(private)

    /// Semi-Lagrangian advection: each cell takes the film from where the flow brings it.
    /// Stam, "Stable Fluids", SIGGRAPH 1999: https://www.dgp.toronto.edu/public_user/stam/reality/Research/pdf/ns.pdf
    private static func advect(
        _ thickness: UnsafeMutableBufferPointer<Float>,
        into advected: UnsafeMutableBufferPointer<Float>,
        flow: Flow,
        dt: Float
    ) {
        let source = UnsafeBufferPointer(thickness)

        for index in 0..<FilmPatch.count {
            let column = index % FilmPatch.size
            let row = index / FilmPatch.size
            let cell = point(of: index)
            let rim = max(1 - simd_length_squared(cell), 0)
            let velocity = flow.velocity(column: column, row: row, rim: rim, thickness: source[index])

            advected[index] = sample(source, at: cell - velocity * dt)
        }
    }

    /// Smooths the film and pulls it towards the moving convection pattern.
    private static func diffuse(
        _ advected: UnsafeMutableBufferPointer<Float>,
        into thickness: UnsafeMutableBufferPointer<Float>,
        flow: Flow,
        forcing: Float
    ) {
        let source = UnsafeBufferPointer(advected)

        for index in 0..<FilmPatch.count {
            let column = index % FilmPatch.size
            let row = index / FilmPatch.size
            let neighbours = value(source, column - 1, row) + value(source, column + 1, row)
                + value(source, column, row - 1) + value(source, column, row + 1)
            let smoothed = simd_mix(source[index], neighbours / 4, Constants.diffusion)
            let forced = simd_mix(smoothed, flow.target(column: column, row: row), forcing)

            thickness[index] = min(max(forced, Constants.minimumThickness), Constants.maximumThickness)
        }
    }

    /// Keeps the volume of film over the disc constant.
    private static func conserve(_ thickness: UnsafeMutableBufferPointer<Float>) {
        var total: Float = 0
        var cells: Float = 0

        for index in 0..<FilmPatch.count where simd_length_squared(point(of: index)) <= 1 {
            total += thickness[index]
            cells += 1
        }

        guard total > 0 else {
            return
        }

        let scale = meanThickness * cells / total

        for index in 0..<FilmPatch.count {
            thickness[index] = min(thickness[index] * scale, Constants.maximumThickness)
        }
    }

    /// Bilinear interpolation between the four cells around `position`.
    private static func sample(_ thickness: UnsafeBufferPointer<Float>, at position: SIMD2<Float>) -> Float {
        let size = Float(FilmPatch.size)
        let grid = simd_clamp((position + 1) / 2 * size - 0.5, SIMD2(repeating: 0), SIMD2(repeating: size - 1))
        let column = min(Int(grid.x), FilmPatch.size - 2)
        let row = min(Int(grid.y), FilmPatch.size - 2)
        let share = grid - SIMD2(Float(column), Float(row))
        let top = simd_mix(value(thickness, column, row), value(thickness, column + 1, row), share.x)
        let bottom = simd_mix(value(thickness, column, row + 1), value(thickness, column + 1, row + 1), share.x)

        return simd_mix(top, bottom, share.y)
    }

    /// The value of a cell, clamped to the grid so the edges repeat outwards.
    private static func value(_ thickness: UnsafeBufferPointer<Float>, _ column: Int, _ row: Int) -> Float {
        let column = min(max(column, 0), FilmPatch.size - 1)
        let row = min(max(row, 0), FilmPatch.size - 1)

        return thickness[row * FilmPatch.size + column]
    }
}

/// One travelling sine wave along an axis of the disc:
/// `amplitude · sin(frequency · x + speed · t + seedPhase · seed + phase)`.
///
/// The frequencies and speeds are deliberately unrelated numbers, so the patterns never repeat in
/// step. The convection speeds are the ones of the colour flow on the Psynex website sphere.
private nonisolated struct Wave {
    // MARK: - Properties(static)

    /// Initial ripple of a new film.
    static let seedRippleX = Self(amplitude: 1, frequency: 4.1, speed: 0, seedPhase: 31)
    static let seedRippleY = Self(amplitude: 1, frequency: 3.3, speed: 0, seedPhase: 17)
    /// Convection cells, multiplied together into a checkerboard of thick and thin spots.
    static let cellColumn = Self(amplitude: 150, frequency: 3.3, speed: 0.82, seedPhase: 17)
    /// A quarter-turn phase makes this one a cosine.
    static let cellRow = Self(amplitude: 1, frequency: 4.4, speed: 0.66, seedPhase: 11, phase: .pi / 2)
    /// Bands that slide across, one per axis.
    static let bandColumn = Self(amplitude: 45, frequency: 5.1, speed: -0.9, seedPhase: 7)
    static let bandRow = Self(amplitude: 45, frequency: 6.2, speed: 0.5, seedPhase: 3)

    // MARK: - Properties(public)

    /// Peak value: nanometres for thickness patterns, 1 for factors.
    let amplitude: Float
    /// Radians per disc radius.
    let frequency: Float
    /// Radians per second.
    let speed: Float
    /// Radians per unit of seed.
    let seedPhase: Float
    /// Fixed offset in radians.
    var phase: Float = 0

    // MARK: - Methods(public)

    func value(at coordinate: Float, time: Float, seed: Float) -> Float {
        amplitude * sin(coordinate * frequency + time * speed + seed * seedPhase + phase)
    }
}

/// The three flows that carry the film during one step, and the pattern the film relaxes towards.
///
/// Everything here is separable (a product of a column term and a row term), so its sines are
/// computed once per row and column instead of once per cell: 48 instead of 576 per bubble.
private nonisolated struct Flow {
    // MARK: - Properties(static)

    /// Drainage speed of film of mean thickness, in radii per second.
    private static let drainSpeed: Float = 0.07
    /// Peak speed of the stirring vortices, in radii per second.
    private static let stirSpeed: Float = 0.25
    /// Spatial frequencies of the vortices; the seed shifts them so every bubble swirls differently.
    private static let stirFrequency = SIMD2<Float>(2.4, 2.0)
    private static let stirSeedSpread = SIMD2<Float>(1, 0.7)
    private static let stirSpeeds = SIMD2<Float>(0.31, -0.23)
    private static let stirSeedPhases = SIMD2<Float>(11, 5)
    /// Near the rim the film is held by the frame of the bubble, so it drains at half speed there.
    private static let rimDrainShare: Float = 0.5
    /// A drained film: thin at the top, thick at the bottom, in nanometres.
    private static let drainedTop: Float = 180
    private static let drainedBottom: Float = 620

    // MARK: - Properties(private)

    private let columnSine: InlineArray<12, Float>
    private let columnCosine: InlineArray<12, Float>
    private let rowSine: InlineArray<12, Float>
    private let rowCosine: InlineArray<12, Float>
    private let stirX: Float
    private let stirY: Float
    private let slosh: SIMD2<Float>
    private let drain: SIMD2<Float>

    /// Separable parts of the convection pattern the film is pulled towards.
    private let cellColumn: InlineArray<12, Float>

    private let cellRow: InlineArray<12, Float>
    private let bandColumn: InlineArray<12, Float>
    private let bandRow: InlineArray<12, Float>

    // MARK: - Init

    /// The stirring is the curl of the stream function `sin(a·x) sin(b·y)`, which makes it
    /// divergence-free: film swirls without piling up. Bridson et al., "Curl-Noise for Procedural
    /// Fluid Flow", SIGGRAPH 2007: https://www.cs.ubc.ca/~rbridson/docs/bridson-siggraph2007-curlnoise.pdf
    init(seed: Float, time: Float, slosh: SIMD2<Float>, drain: SIMD2<Float>) {
        let frequency = Self.stirFrequency + seed * Self.stirSeedSpread
        let a = frequency.x
        let b = frequency.y
        var columnSine = InlineArray<12, Float>(repeating: 0)
        var columnCosine = InlineArray<12, Float>(repeating: 0)
        var rowSine = InlineArray<12, Float>(repeating: 0)
        var rowCosine = InlineArray<12, Float>(repeating: 0)
        var cellColumn = InlineArray<12, Float>(repeating: 0)
        var cellRow = InlineArray<12, Float>(repeating: 0)
        var bandColumn = InlineArray<12, Float>(repeating: 0)
        var bandRow = InlineArray<12, Float>(repeating: 0)

        for cell in 0..<FilmPatch.size {
            let coordinate = (Float(cell) + 0.5) / Float(FilmPatch.size) * 2 - 1
            let x = coordinate * a + time * Self.stirSpeeds.x + seed * Self.stirSeedPhases.x
            let y = coordinate * b + time * Self.stirSpeeds.y + seed * Self.stirSeedPhases.y
            columnSine[cell] = sin(x)
            columnCosine[cell] = cos(x)
            rowSine[cell] = sin(y)
            rowCosine[cell] = cos(y)
            // Drifting convection cells and bands over the drained profile.
            cellColumn[cell] = Wave.cellColumn.value(at: coordinate, time: time, seed: seed)
            cellRow[cell] = Wave.cellRow.value(at: coordinate, time: time, seed: seed)
            bandColumn[cell] = Wave.bandColumn.value(at: coordinate, time: time, seed: seed)
            bandRow[cell] = simd_mix(Self.drainedTop, Self.drainedBottom, simd_smoothstep(-1, 1, coordinate))
                + Wave.bandRow.value(at: coordinate, time: time, seed: seed)
        }

        self.columnSine = columnSine
        self.columnCosine = columnCosine
        self.rowSine = rowSine
        self.rowCosine = rowCosine
        stirX = Self.stirSpeed * b / max(a, b)
        stirY = -Self.stirSpeed * a / max(a, b)
        self.slosh = slosh
        self.drain = drain
        self.cellColumn = cellColumn
        self.cellRow = cellRow
        self.bandColumn = bandColumn
        self.bandRow = bandRow
    }

    // MARK: - Methods(public)

    /// The thickness the film relaxes towards at a cell, in nanometres: real films keep regenerating
    /// structure through convection and surface-tension flows, so the colours never settle.
    func target(column: Int, row: Int) -> Float {
        bandRow[row] + bandColumn[column] + cellColumn[column] * cellRow[row]
    }

    /// Film velocity at a cell, in radii per second.
    ///
    /// - Parameter rim: 1 at the centre of the disc, falling to 0 at the outline.
    func velocity(column: Int, row: Int, rim: Float, thickness: Float) -> SIMD2<Float> {
        // Thick film drains faster; the rim holds the film back.
        let rimHold = Self.rimDrainShare + (1 - Self.rimDrainShare) * rim
        let drainFlow = drain * (Self.drainSpeed * thickness / FilmFlow.meanThickness * rimHold)
        let stir = SIMD2(stirX * columnSine[column] * rowCosine[row], stirY * columnCosine[column] * rowSine[row])

        return drainFlow + stir + slosh * rim
    }
}
