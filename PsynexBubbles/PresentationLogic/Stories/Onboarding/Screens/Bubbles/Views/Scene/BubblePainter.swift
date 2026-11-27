//
//  BubblePainter.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import SwiftUI

/// Draws one bubble below the film.
///
/// Built once per frame by ``BubbleFieldView`` and called for each sprite. Each bubble is drawn
/// in its own space: translated to its centre and stretched by its deformation, so a round
/// portrait wobbles with the film above it.
struct BubblePainter {
    // MARK: - Nested Types

    private enum Constants {
        /// The portrait stays just inside the film rim.
        static let portraitShare: CGFloat = 0.985
        /// Matches `film::popSweep` in the shader.
        static let popSweepDuration: Float = 0.08
        /// Points (pt); the outline drawn when there is no film.
        static let matteRingWidth: CGFloat = 1.5
        /// Points (pt); the outline under Increase Contrast.
        static let contrastRingWidth: CGFloat = 2.5
        /// Seconds the matte pop ring takes to widen and fade.
        static let popRingDuration: Float = 0.3
        /// How far the matte pop ring widens, as a share of the radius.
        static let popRingGrowth: CGFloat = 0.35
        /// The seed is a faint tint that deepens towards its rim.
        static let seedCentreOpacity = 0.08
        static let seedRimOpacity = 0.28
        /// The blue glow under the seed reaches this many seed radii.
        static let seedGlowReach: CGFloat = 2.2
        /// Opacity of the seed glow at its centre.
        static let seedGlowOpacity = 0.22
        /// The grey disc shown while portraits are still loading.
        static let placeholderOpacity = 0.35
        /// Share of opacity the portrait loses while the hole sweeps across it.
        static let popFade: Double = 0.25
        /// Seconds the last bubble takes to cross-fade from portrait to the "you" mark.
        static let markFadeDuration: Float = 0.5
    }

    // MARK: - Properties(public)

    /// Portraits and the self mark; `nil` while loading, which draws placeholders.
    let assets: SceneAssets?

    /// Person index for each bubble.
    let portraitOrder: [Int]

    /// Whether the film layer draws above; without it each bubble gets a plain ring.
    let hasFilm: Bool
    /// Whether pops throw droplets; off below the full quality tier.
    let hasDroplets: Bool
    /// Increase Contrast: thicker rings in the ink colour.
    let isContrastIncreased: Bool

    /// Seconds since one bubble was left.
    let finaleAge: Float

    // MARK: - Methods(static)

    /// The affine stretch of a bubble's deformation, shared with the film coverage so both layers wobble alike.
    ///
    /// - Parameter deformation: Components `(a, b)` of the traceless stretch tensor.
    static func stretch(_ deformation: SIMD2<Float>) -> CGAffineTransform {
        let matrix = DeformationSpring.matrix(deformation)

        return CGAffineTransform(
            a: CGFloat(matrix.x),
            b: CGFloat(matrix.y),
            c: CGFloat(matrix.y),
            d: CGFloat(matrix.z),
            tx: 0,
            ty: 0
        )
    }

    /// A circle centred on the origin, in points (pt).
    static func circle(radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2))
    }

    // MARK: - Methods(public)

    /// Draws the sprite's droplets in screen space, then the seed tint or the portrait in bubble space.
    func draw(_ sprite: BubbleSprite, in context: GraphicsContext) {
        if hasDroplets {
            drawDroplets(of: sprite, in: context)
        }

        if sprite.kind == .seed {
            drawSeedGlow(of: sprite, in: context)
        }

        var context = context
        context.translateBy(x: CGFloat(sprite.center.x), y: CGFloat(sprite.center.y))
        context.concatenate(Self.stretch(sprite.deformation))
        context.opacity = Double(sprite.opacity)

        switch sprite.kind {
        case .seed:
            drawSeed(radius: CGFloat(sprite.radius), in: context)
        case .person:
            drawPortrait(of: sprite, in: context)
        }

        if !hasFilm {
            drawRing(of: sprite, in: context)
        }
    }

    // MARK: - Methods(private)

    /// The matte outline; while popping it widens and fades instead of the film's rainbow rim.
    private func drawRing(of sprite: BubbleSprite, in context: GraphicsContext) {
        var context = context
        var radius = CGFloat(sprite.radius)
        let color = Color(isContrastIncreased ? .ink : .muted)
        let width = isContrastIncreased ? Constants.contrastRingWidth : Constants.matteRingWidth

        if let popAge = sprite.popAge {
            let progress = min(popAge / Constants.popRingDuration, 1)
            radius *= 1 + Constants.popRingGrowth * CGFloat(progress)
            context.opacity *= Double(1 - progress)
        }

        context.stroke(Self.circle(radius: radius), with: .color(color), lineWidth: width)
    }

    /// A soft blue light under the seed; it follows the finger because the seed does.
    private func drawSeedGlow(of sprite: BubbleSprite, in context: GraphicsContext) {
        let reach = CGFloat(sprite.radius) * Constants.seedGlowReach
        let centre = CGPoint(sprite.center)
        let bounds = CGRect(origin: centre, size: .zero).insetBy(dx: -reach, dy: -reach)
        let glow = Gradient(colors: [
            Color(.psynexBlue).opacity(Constants.seedGlowOpacity * Double(sprite.opacity)),
            Color(.psynexBlue).opacity(0)
        ])

        context.fill(
            Path(ellipseIn: bounds),
            with: .radialGradient(glow, center: centre, startRadius: 0, endRadius: reach)
        )
    }

    private func drawSeed(radius: CGFloat, in context: GraphicsContext) {
        let tint = Gradient(colors: [
            Color(.psynexCyan).opacity(Constants.seedCentreOpacity),
            Color(.psynexBlue).opacity(Constants.seedRimOpacity)
        ])

        context.fill(
            Self.circle(radius: radius),
            with: .radialGradient(tint, center: .zero, startRadius: 0, endRadius: radius)
        )
    }

    private func drawPortrait(of sprite: BubbleSprite, in context: GraphicsContext) {
        var context = context
        let radius = CGFloat(sprite.radius) * Constants.portraitShare

        // The face goes with the film: the hole opens from the touch point and wipes it away,
        // under the rainbow rim the shader draws on the hole edge.
        if let popAge = sprite.popAge {
            let sweep = CGFloat(popAge / Constants.popSweepDuration)
            let holeRadius = 2 * radius * sweep
            let origin = CGPoint(x: CGFloat(sprite.popOrigin.x) * radius, y: CGFloat(sprite.popOrigin.y) * radius)
            let hole = CGRect(origin: origin, size: .zero).insetBy(dx: -holeRadius, dy: -holeRadius)

            context.clip(to: Path(ellipseIn: hole), options: .inverse)
            context.opacity *= Double(1 - Constants.popFade * min(sweep, 1))
        }

        let bounds = CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)
        let markShare = sprite.isLast ? Double(min(finaleAge / Constants.markFadeDuration, 1)) : 0
        let bubble = sprite.id.rawValue
        let index = bubble < portraitOrder.count ? portraitOrder[bubble] : bubble

        if let portraits = assets?.portraits, index < portraits.count {
            var portrait = context
            portrait.opacity *= 1 - markShare
            portrait.draw(portraits[index], in: bounds)
        }
        else {
            context.fill(Self.circle(radius: radius), with: .color(Color(.muted).opacity(Constants.placeholderOpacity)))
        }

        if markShare > 0, let mark = assets?.selfMark {
            var markContext = context
            markContext.opacity *= markShare
            markContext.draw(mark, in: bounds)
        }
    }

    private func drawDroplets(of sprite: BubbleSprite, in context: GraphicsContext) {
        DropletField.forEach(of: sprite) { droplet in
            let radius = CGFloat(droplet.radius)
            let bounds = CGRect(origin: CGPoint(droplet.position), size: .zero).insetBy(dx: -radius, dy: -radius)

            context.fill(Path(ellipseIn: bounds), with: .color(Color(.psynexBlue).opacity(Double(droplet.opacity))))
        }
    }
}
