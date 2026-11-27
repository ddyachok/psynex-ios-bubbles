//
//  BubblesScreen.swift
//  PsynexBubbles
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import SwiftUI

/// The bubble scene: background, portraits, film, controls and the touch handling that feeds the view model.
///
/// Layers from back to front: ``AmbientBackgroundView``, ``BubbleFieldView`` and ``FilmOverlayView``
/// in one drawing group (receives touches), the hint, the still caption and the start button, then the top controls.
/// The screen measures the safe area and button frames into ``SceneGeometry`` and passes the
/// resulting layout on, and reports the accessibility settings that pick the ``PresentationMode``.
struct BubblesScreen<ViewModel: BubblesViewModelType>: View {
    // MARK: - Properties

    @State private var viewModel: ViewModel
    /// Measurements that become the scene layout once complete.
    @State private var geometry = SceneGeometry()
    /// True while a finger is down; resets on its own when the system cancels the gesture.
    @GestureState private var isPressed = false
    /// Whether the view model was told about the current touch, so the start is sent once.
    @State private var hasTouchBegun = false

    /// The reviewer button's icon grows with Dynamic Type.
    @ScaledMetric(relativeTo: .headline)
    private var reviewerIconSize = Spacing.controlLabelHeight

    @Environment(\.scenePhase)
    private var scenePhase

    @Environment(\.accessibilityReduceMotion)
    private var isReduceMotionOn

    @Environment(\.accessibilityVoiceOverEnabled)
    private var isVoiceOverOn

    @Environment(\.accessibilitySwitchControlEnabled)
    private var isSwitchControlOn

    @Environment(\.accessibilityReduceTransparency)
    private var isReduceTransparencyOn

    @Environment(\.accessibilityReduceHighlightingEffects)
    private var isReduceHighlightingOn

    /// The settings the view model turns into a mode and a look.
    private var accessibility: AccessibilitySettings {
        AccessibilitySettings(
            isReduceMotionOn: isReduceMotionOn,
            isVoiceOverOn: isVoiceOverOn,
            isSwitchControlOn: isSwitchControlOn,
            isReduceTransparencyOn: isReduceTransparencyOn,
            isReduceHighlightingOn: isReduceHighlightingOn
        )
    }

    /// Where the background bloom starts: the seed's rest position, in points (pt).
    private var seedOrigin: CGPoint {
        guard let layout = viewModel.layout else {
            return .zero
        }

        return CGPoint(layout.seedRest)
    }

    /// Reports the touch on the way down, and a gesture taken over by the system as a cancel.
    private var touch: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($isPressed) { _, isPressed, _ in
                isPressed = true
            }
            .onChanged { value in
                if !hasTouchBegun {
                    hasTouchBegun = true
                    viewModel.touchBegan(at: value.startLocation)
                }

                if value.translation != .zero {
                    viewModel.touchMoved(to: value.location, velocity: value.velocity)
                }
            }
            .onEnded { value in
                hasTouchBegun = false
                viewModel.touchEnded(velocity: value.velocity)
            }
    }

    var body: some View {
        ZStack {
            scene
            controls
        }
        .onChange(of: isPressed) { _, isPressed in
            // Runs after `onEnded`; reaching it with a live touch means the gesture was cancelled.
            if !isPressed, hasTouchBegun {
                hasTouchBegun = false
                viewModel.touchCancelled()
            }
        }
        .onChange(of: accessibility, initial: true) { _, settings in
            viewModel.accessibilityChanged(settings)
        }
        .animation(MotionTokens.modeChange, value: viewModel.mode)
        .onAppear(perform: viewModel.onAppear)
        .onDisappear(perform: viewModel.onDisappear)
        .onChange(of: scenePhase) { _, phase in
            viewModel.sceneActivityChanged(isActive: phase == .active)
        }
        .onChange(of: geometry) { _, geometry in
            if let layout = geometry.layout {
                viewModel.layoutChanged(layout)
            }
        }
    }

    // MARK: - Subviews

    private var scene: some View {
        ZStack {
            AmbientBackgroundView(
                introID: viewModel.introID,
                origin: seedOrigin,
                isStill: viewModel.mode == .still,
                isMatte: viewModel.isMatte
            )

            bubbles

            SeedHintView(viewModel: viewModel)

            if viewModel.mode == .still {
                StillCaptionView(viewModel: viewModel)
                    .transition(.psynexAppear)
            }

            StartButton(viewModel: viewModel)
                .accessibilitySortPriority(AccessibilityOrder.start)
                .animation(MotionTokens.appear, value: viewModel.phase)
        }
        .onGeometryChange(for: CGSize.self, of: \.size) { size in
            geometry.size = size
        }
        .ignoresSafeArea()
        .defersSystemGestures(on: .bottom)
    }

    /// Portraits and film, drawn into one layer.
    ///
    /// As two layers each had its own queue of drawing surfaces, so under load one could reach the
    /// screen a frame after the other: the film stood off the faces for a frame, plain to see in a
    /// 60 fps screen recording. One layer cannot drift apart, and the system blends one full-screen
    /// transparent layer instead of two. The film stays a `.colorEffect` inside the group.
    private var bubbles: some View {
        ZStack {
            BubbleFieldView(viewModel: viewModel)

            if !viewModel.isMatte {
                FilmOverlayView(viewModel: viewModel)
            }
        }
        .drawingGroup()
        .contentShape(.rect)
        .gesture(touch)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            // No GlassEffectContainer: measured with Time Profiler, the shared container cost about
            // 20 ms of main-thread time per second while the scene animates behind it; the buttons are
            // far apart, so they never merge anyway.
            HStack(alignment: .top) {
                reviewerButton
                    .onGeometryChange(for: CGRect.self, of: \.globalFrame) { frame in
                        geometry.reviewerButton = frame
                    }

                Spacer()

                SkipButton(action: viewModel.didTapSkip)
                    .accessibilitySortPriority(AccessibilityOrder.skip)
                    .onGeometryChange(for: CGRect.self, of: \.globalFrame) { frame in
                        geometry.skipButton = frame
                    }
            }

            PerformanceHUDView(viewModel: viewModel)

            Spacer()
                .allowsHitTesting(false)
        }
        .padding(.horizontal, Spacing.medium)
        .onGeometryChange(for: CGRect.self, of: \.globalFrame) { frame in
            geometry.safeArea = frame
        }
    }

    private var reviewerButton: some View {
        Button {
            viewModel.didTapReviewerPanel()
        } label: {
            Image(symbol: .reviewerPanel)
                .frame(width: reviewerIconSize, height: reviewerIconSize)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel(Text(.reviewerTitle))
    }

    // MARK: - Init

    /// Creates the screen; the autoclosure builds the view model only once, on first render.
    init(viewModel: @autoclosure @escaping () -> ViewModel) {
        _viewModel = State(wrappedValue: viewModel())
    }
}
