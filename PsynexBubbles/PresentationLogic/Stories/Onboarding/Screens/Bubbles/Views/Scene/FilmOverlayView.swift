//
//  FilmOverlayView.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import SwiftUI

/// The soap film over all bubbles, drawn by a Metal shader.
///
/// Draws nothing without a film texture or with the film turned off. Strategies:
/// - S3 (`indexed`): a coverage `Canvas` encodes each pixel's bubble index in its red channel,
///   and one `.colorEffect` pass shades the whole layer.
/// - S1 (`loop`): the same coverage, but the shader loops over all bubbles per pixel.
/// - S2 (`perBubble`): one layer per bubble, each with its own colour shader filter.
///
/// Shaders in SwiftUI after Apple's WWDC24 session
/// [Create custom visual effects with SwiftUI](https://developer.apple.com/videos/play/wwdc2024/10151/).
struct FilmOverlayView<ViewModel: BubblesViewModelType>: View {
    // MARK: - Properties

    let viewModel: ViewModel

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        let frame = viewModel.frame
        let strategy = viewModel.overrides.filmStrategy

        if let table = viewModel.assets?.filmTable, frame.count >= 1, strategy != .off {
            let scene = FilmScene(
                time: frame.time,
                light: frame.light,
                quality: viewModel.qualityTier,
                model: viewModel.overrides.filmModel,
                isDark: colorScheme == .dark
            )

            Group {
                if strategy == .perBubble {
                    layers(frame: frame, scene: scene, table: table)
                }
                else {
                    let parameters = FilmParameters.values(for: frame)
                    let thickness = frame.thickness

                    coverage(frame: frame)
                        .colorEffect(
                            BubbleFilm.shader(
                                parameters: parameters,
                                thickness: thickness,
                                scene: scene,
                                table: table,
                                strategy: strategy
                            )
                        )
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    // MARK: - Methods

    /// Flat shapes whose colour tells the shader which bubble a pixel belongs to.
    private func coverage(frame: BubbleFrame) -> some View {
        Canvas(colorMode: .nonLinear, rendersAsynchronously: false) { context, _ in
            // Popping bubbles go first, so their ring never hides the film of a whole neighbour.
            for isPopping in [true, false] {
                for index in 0..<frame.count where (frame.sprites[index].popAge != nil) == isPopping {
                    fillShape(of: frame.sprites[index], index: index, in: context)
                }
            }
        }
    }

    /// S2: one filtered layer per bubble.
    private func layers(frame: BubbleFrame, scene: FilmScene, table: Image) -> some View {
        Canvas(colorMode: .nonLinear, rendersAsynchronously: false) { context, _ in
            for index in 0..<frame.count {
                var parameters: [Float] = []
                FilmParameters.append(frame.sprites[index], to: &parameters)
                let thickness = FilmParameters.thickness(at: index, in: frame)
                let shader = BubbleFilm.shader(parameters: parameters, thickness: thickness, scene: scene, table: table)

                context.drawLayer { layer in
                    layer.addFilter(.colorShader(shader))
                    fillShape(of: frame.sprites[index], index: 0, in: layer)
                }
            }
        }
    }

    /// Fills the area the film of one bubble may cover, with the bubble index coded in red.
    ///
    /// Drawn without anti-aliasing, because a blended edge would decode to a wrong index.
    private func fillShape(of sprite: BubbleSprite, index: Int, in context: GraphicsContext) {
        var context = context
        context.translateBy(x: CGFloat(sprite.center.x), y: CGFloat(sprite.center.y))
        context.concatenate(BubblePainter.stretch(sprite.deformation))

        // A whole bubble covers only its outline, so neighbours do not overwrite each other.
        let radius = sprite.popAge == nil
            ? sprite.radius + FilmParameters.edgeMargin
            : sprite.radius * FilmParameters.popReach
        context.fill(
            BubblePainter.circle(radius: CGFloat(radius)),
            with: .color(FilmIndexColors.all[index]),
            style: FillStyle(antialiased: false)
        )
    }
}

/// The colour that codes each bubble index for ``FilmOverlayView``, built once instead of once per
/// bubble per frame. Red sits in the centre of the index's band, so GPU rounding cannot reach a
/// neighbour. A separate type, because a generic view cannot hold a stored static property.
private enum FilmIndexColors {
    static let all: [Color] = (0..<FilmParameters.capacity).map { index in
        Color(.sRGB, red: (Double(index) + 0.5) / Double(FilmParameters.capacity), green: 1, blue: 0)
    }
}
