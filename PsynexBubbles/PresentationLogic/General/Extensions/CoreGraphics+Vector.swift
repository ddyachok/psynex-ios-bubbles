//
//  CoreGraphics+Vector.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import CoreGraphics

nonisolated extension CGPoint {
    // MARK: - Properties(public)

    /// The point as a `Float` vector, the type the physics and the shaders work in.
    var vector: SIMD2<Float> { SIMD2(Float(x), Float(y)) }

    // MARK: - Init

    /// Creates a point from a simulation vector, in points (pt).
    init(_ vector: SIMD2<Float>) {
        self.init(x: CGFloat(vector.x), y: CGFloat(vector.y))
    }
}

nonisolated extension CGSize {
    /// The size as a `Float` vector (width, height), in points (pt).
    var vector: SIMD2<Float> { SIMD2(Float(width), Float(height)) }
}
