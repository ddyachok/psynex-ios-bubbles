//
//  BubblesViewModelTests.swift
//  PsynexBubblesTests
//
//  Created by Danylo Dyachok on 26.11.2026.
//

import CoreGraphics
import Testing
@testable import PsynexBubbles

@Suite("Bubbles View Model")
struct BubblesViewModelTests {
    @MainActor
    private final class EventLog {
        var starts = 0
        var skips = 0
        var reviewerPanels = 0
    }

    @MainActor
    private struct TestData {
        let sut: BubblesViewModel
        let motion = FakeMotionService()
        let driver = FakeFrameDriver()
        let events = EventLog()
        let loader = FakeSceneAssetsLoader()
        let feedback = FakeFeedbackService()
        let conditions = FakeDeviceConditionsService()
        let layout = SimulationFactory.layout()

        var seed: CGPoint { CGPoint(layout.seedRest) }

        init(accessibility: AccessibilitySettings = AccessibilitySettings()) {
            let events = events
            sut = BubblesViewModel(
                dependencies: .init(
                    motion: motion,
                    frameDriver: driver,
                    assetsLoader: loader,
                    feedback: feedback,
                    deviceConditions: conditions,
                    hintDelay: .zero,
                    randomSeed: 7
                ),
                events: .init(
                    onStart: {
                        events.starts += 1
                    },
                    onSkip: {
                        events.skips += 1
                    },
                    onShowReviewerPanel: {
                        events.reviewerPanels += 1
                    }
                )
            )
            sut.accessibilityChanged(accessibility)
            sut.onAppear()
            sut.layoutChanged(layout)
            // The seed enters from below the screen.
            driver.run(seconds: 1.5)
        }

        /// Drags the seed to a height given as a share of the screen and lets it go.
        func swipe(toHeightShare share: Float) {
            let target = CGPoint(x: seed.x, y: CGFloat(layout.size.y * share))
            sut.touchBegan(at: seed)
            sut.touchMoved(to: target, velocity: .zero)
            sut.touchEnded(velocity: .zero)
        }

        func burstAndSettle() {
            swipe(toHeightShare: 0.3)
            driver.run(seconds: 5)
        }

        /// Touches every bubble until one is left.
        func popAllButOne() {
            while sut.phase != .lastOne, let sprite = (0..<sut.frame.count).lazy.map({ sut.frame.sprites[$0] }).first(where: {
                $0.popAge == nil
            }) {
                sut.touchBegan(at: CGPoint(sprite.center))
                sut.touchEnded(velocity: .zero)
                driver.run(seconds: 0.5)
            }
        }
    }

    @MainActor
    @Suite("Frame Pacing")
    struct FramePacing {
        @Test
        func testWhenFramesStayBusyAt120HzShouldHold60Hz() {
            // Arrange
            let data = TestData()
            data.burstAndSettle()

            // Act
            data.driver.run(seconds: 0.2, rate: 120, work: 0.0086)

            // Assert
            #expect(data.driver.ceiling == 60)
        }

        @Test
        func testWhenHoldEndsShouldReturnTo120Hz() {
            // Arrange
            let data = TestData()
            data.burstAndSettle()
            data.driver.run(seconds: 0.2, rate: 120, work: 0.0086)

            // Act
            data.driver.run(seconds: 11, rate: 60, work: 0.004)

            // Assert
            #expect(data.driver.ceiling == 120)
        }

        @Test
        func testWhenOneFrameIsSlowShouldKeep120Hz() {
            // Arrange
            let data = TestData()
            data.burstAndSettle()

            // Act
            data.driver.run(seconds: 0.1, rate: 120, work: 0.0035)
            data.driver.run(seconds: 1.0 / 120, rate: 120, work: 0.0126)
            data.driver.run(seconds: 0.1, rate: 120, work: 0.0035)

            // Assert
            #expect(data.driver.ceiling == 120)
        }
    }

    @MainActor
    @Suite("Seed")
    struct Seed {
        @Test
        func testWhenLaidOutShouldShowRestingSeed() {
            // Arrange
            let data = TestData()

            // Act
            let frame = data.sut.frame

            // Assert
            #expect(frame.count == 1)
            #expect(frame.sprites[0].kind == .seed)
            #expect(data.sut.phase == .idle)
            #expect(data.sut.isHintVisible)
        }

        @Test
        func testWhenSeedIsGrabbedShouldHideHintAndDrag() {
            // Arrange
            let data = TestData()

            // Act
            data.sut.touchBegan(at: data.seed)

            // Assert
            #expect(data.sut.phase == .dragging)
            #expect(!data.sut.isHintVisible)
        }

        @Test
        func testWhenFlickedUpBelowMidlineShouldBurst() {
            // Arrange
            let data = TestData()
            let target = CGPoint(x: data.seed.x, y: CGFloat(data.layout.size.y * 0.65))

            // Act
            data.sut.touchBegan(at: data.seed)
            data.sut.touchMoved(to: target, velocity: CGSize(width: 0, height: -1500))
            data.sut.touchEnded(velocity: CGSize(width: 0, height: -1500))

            // Assert
            #expect(data.sut.phase == .bursting)
        }

        @Test
        func testWhenReleasedBelowMidlineShouldReturnAndShowHintAgain() async {
            // Arrange
            let data = TestData()

            // Act
            data.swipe(toHeightShare: 0.6)
            let phaseAfterRelease = data.sut.phase
            await data.sut.currentHintTask?.value
            data.driver.run(seconds: 2)

            // Assert
            #expect(phaseAfterRelease == .returning)
            #expect(data.sut.phase == .idle)
            #expect(data.sut.isHintVisible)
        }

        @Test
        func testWhenReleasedAboveMidlineShouldBurstThenFloat() {
            // Arrange
            let data = TestData()

            // Act
            data.swipe(toHeightShare: 0.4)
            let phaseAfterRelease = data.sut.phase
            data.driver.run(seconds: 2)

            // Assert
            #expect(phaseAfterRelease == .bursting)
            #expect(data.sut.phase == .floating)
            #expect(data.sut.frame.count == 30)
        }

        @Test
        func testWhenGrabbedWhileReturningShouldDragAgain() {
            // Arrange
            let data = TestData()
            data.swipe(toHeightShare: 0.6)
            data.driver.run(seconds: 0.05)

            // Act
            data.sut.touchBegan(at: CGPoint(data.sut.frame.sprites[0].center))

            // Assert
            #expect(data.sut.phase == .dragging)
        }

        @Test
        func testWhenGestureIsCancelledShouldTreatItAsRelease() {
            // Arrange
            let data = TestData()
            data.sut.touchBegan(at: data.seed)

            // Act
            data.sut.touchCancelled()

            // Assert
            #expect(data.sut.phase == .returning)
        }
    }

    @MainActor
    @Suite("Popping")
    struct Popping {
        @Test
        func testWhenBubbleIsTouchedShouldPopInSameFrame() {
            // Arrange
            let data = TestData()
            data.burstAndSettle()
            let sprite = data.sut.frame.sprites[5]

            // Act
            data.sut.touchBegan(at: CGPoint(sprite.center))

            // Assert
            #expect(data.sut.frame.sprites[5].popAge != nil)
        }

        @Test
        func testWhenOneBubbleIsLeftShouldBecomeStartButton() {
            // Arrange
            let data = TestData()
            data.burstAndSettle()

            // Act
            data.popAllButOne()
            data.sut.didTapStart()

            // Assert
            #expect(data.sut.phase == .lastOne)
            #expect(data.events.starts == 1)
        }

        @Test
        func testWhenStartIsTappedEarlyShouldIgnoreIt() {
            // Arrange
            let data = TestData()

            // Act
            data.sut.didTapStart()

            // Assert
            #expect(data.events.starts == 0)
        }

        @Test
        func testWhenSkipIsTappedShouldReportSkip() {
            // Arrange
            let data = TestData()

            // Act
            data.sut.didTapSkip()

            // Assert
            #expect(data.events.skips == 1)
        }

        @Test
        func testWhenReviewerButtonIsTappedShouldAskCoordinator() {
            // Arrange
            let data = TestData()

            // Act
            data.sut.didTapReviewerPanel()

            // Assert
            #expect(data.events.reviewerPanels == 1)
        }

        @Test
        func testWhenSceneRestartsShouldShuffleEveryPerson() {
            // Arrange
            let data = TestData()
            let first = data.sut.portraitOrder

            // Act
            data.sut.didTapReplay()

            // Assert
            #expect(first.sorted() == Array(Person.catalog.indices))
            #expect(data.sut.portraitOrder.sorted() == Array(Person.catalog.indices))
            #expect(data.sut.portraitOrder != first)
        }

        @Test
        func testWhenReplayedShouldRestoreSeed() {
            // Arrange
            let data = TestData()
            data.burstAndSettle()

            // Act
            data.sut.didTapReplay()
            let isHintShownAtOnce = data.sut.isHintVisible
            data.driver.run(seconds: 1.5)

            // Assert
            #expect(!isHintShownAtOnce)
            #expect(data.sut.phase == .idle)
            #expect(data.sut.frame.count == 1)
            #expect(data.sut.isHintVisible)
        }
    }

    @MainActor
    @Suite("Feedback")
    struct Feedback {
        @Test
        func testWhenSwipingThroughShouldPrepareTickAndBurst() {
            // Arrange
            let data = TestData()

            // Act
            data.swipe(toHeightShare: 0.3)

            // Assert
            #expect(data.feedback.events.suffix(4) == [.prepare, .grab, .thresholdCrossed, .burst])
        }

        @Test
        func testWhenPoppingShouldSendOnePopPerBubble() {
            // Arrange
            let data = TestData()
            data.burstAndSettle()
            let sprite = data.sut.frame.sprites[3]

            // Act
            data.sut.touchBegan(at: CGPoint(sprite.center))
            data.sut.touchEnded(velocity: .zero)
            data.sut.touchBegan(at: CGPoint(sprite.center))

            // Assert
            let pops = data.feedback.events.count { event in
                guard case .pop = event else {
                    return false
                }

                return true
            }
            #expect(pops == 1)
        }

        @Test
        func testWhenOpeningSettlesShouldTapOnce() {
            // Arrange
            let data = TestData()

            // Act
            let settles = data.feedback.events.count { $0 == .settle }

            // Assert
            #expect(settles == 1)
            #expect(data.sut.introID == 1)
        }

        @Test
        func testWhenSceneBecomesInactiveShouldSuspend() {
            // Arrange
            let data = TestData()

            // Act
            data.sut.sceneActivityChanged(isActive: false)

            // Assert
            #expect(data.feedback.events.last == .suspend)
        }
    }

    @MainActor
    @Suite("Quality")
    struct Quality {
        @Test
        func testWhenPanelSetsSeriousShouldReduceBubblesWithoutRestart() {
            // Arrange
            let data = TestData()
            data.burstAndSettle()
            let phase = data.sut.phase

            // Act
            data.sut.overrides.thermal = .serious
            data.driver.run(seconds: 4)

            // Assert
            #expect(data.sut.qualityTier == .reduced)
            #expect(data.sut.frame.count == 18)
            #expect(data.sut.phase == phase)
            #expect(data.driver.ceiling == 60)
        }

        @Test
        func testWhenDeviceRecoversShouldBringBubblesBackAfterDelay() async {
            // Arrange
            let data = TestData()
            data.burstAndSettle()
            data.sut.overrides.isLowPowerModeEnabled = true
            data.driver.run(seconds: 2)

            // Act
            data.sut.overrides.isLowPowerModeEnabled = false
            data.driver.run(seconds: 5)
            let early = data.sut.qualityTier
            data.driver.run(seconds: 12)

            // Assert
            #expect(early == .reduced)
            #expect(data.sut.qualityTier == .full)
            #expect(data.sut.frame.count == 30)
        }

        @Test
        func testWhenDeviceReportsSeriousShouldReduce() async {
            // Arrange
            let data = TestData()

            // Act
            data.conditions.continuation.yield(DeviceConditions(thermal: .serious))

            while data.sut.qualityTier == .full {
                await Task.yield()
            }

            // Assert
            #expect(data.sut.qualityTier == .reduced)
        }
    }

    @MainActor
    @Suite("Lifecycle")
    struct Lifecycle {
        @Test
        func testWhenAppearingTwiceShouldPrepareAssetsOnce() async {
            // Arrange
            let data = TestData()

            // Act
            data.sut.onAppear()
            await data.sut.currentPreparationTask?.value
            data.sut.onAppear()

            // Assert
            #expect(data.loader.loadsCount == 1)
            #expect(data.sut.assets != nil)
        }

        @Test
        func testWhenScreenDisappearsShouldStopServices() {
            // Arrange
            let data = TestData()

            // Act
            data.sut.onDisappear()

            // Assert
            #expect(!data.driver.isRunning)
            #expect(!data.motion.isRunning)
        }

        @Test
        func testWhenSceneBecomesInactiveShouldStopAndResume() {
            // Arrange
            let data = TestData()

            // Act
            data.sut.sceneActivityChanged(isActive: false)
            let wasRunning = data.driver.isRunning || data.motion.isRunning
            data.sut.sceneActivityChanged(isActive: true)

            // Assert
            #expect(!wasRunning)
            #expect(data.driver.isRunning)
            #expect(data.motion.isRunning)
        }

        @Test
        func testWhenNothingHappensShouldSlowDown() {
            // Arrange
            let data = TestData()

            // Act
            data.driver.run(seconds: 1.5)
            let calm = data.driver.pace
            data.driver.run(seconds: 18)
            let asleep = data.driver.pace
            data.sut.touchBegan(at: data.seed)

            // Assert
            #expect(calm == .drifting)
            #expect(asleep == .idle)
            #expect(data.driver.pace == .interactive)
        }
    }

    @MainActor
    @Suite("Accessibility")
    struct Accessibility {
        @Test(arguments: [
            AccessibilitySettings(isReduceMotionOn: true),
            AccessibilitySettings(isVoiceOverOn: true),
            AccessibilitySettings(isSwitchControlOn: true)
        ])
        func testWhenStillIsPreferredShouldShowOneBubbleWithoutRunning(settings: AccessibilitySettings) {
            // Arrange
            let data = TestData(accessibility: settings)

            // Act
            let frame = data.sut.frame

            // Assert
            #expect(data.sut.mode == .still)
            #expect(data.sut.simulation == nil)
            #expect(!data.driver.isRunning)
            #expect(!data.motion.isRunning)
            #expect(frame.count == 1)
            #expect(frame.sprites[0].isLast)
            #expect(!data.sut.isHintVisible)
        }

        @Test
        func testWhenStillStartIsTappedShouldReportStart() {
            // Arrange
            let data = TestData(accessibility: AccessibilitySettings(isVoiceOverOn: true))

            // Act
            data.sut.didTapStart()

            // Assert
            #expect(data.events.starts == 1)
        }

        @Test
        func testWhenReduceMotionTurnsOffShouldStartScene() {
            // Arrange
            let data = TestData(accessibility: AccessibilitySettings(isReduceMotionOn: true))

            // Act
            data.sut.accessibilityChanged(AccessibilitySettings())
            data.driver.run(seconds: 1.5)

            // Assert
            #expect(data.sut.mode == .interactive)
            #expect(data.driver.isRunning)
            #expect(data.motion.isRunning)
            #expect(data.sut.frame.sprites[0].kind == .seed)
        }

        @Test
        func testWhenReduceMotionTurnsOnWhileDraggingShouldStopScene() {
            // Arrange
            let data = TestData()
            data.sut.touchBegan(at: data.seed)

            // Act
            data.sut.accessibilityChanged(AccessibilitySettings(isReduceMotionOn: true))

            // Assert
            #expect(data.sut.mode == .still)
            #expect(!data.driver.isRunning)
            #expect(!data.motion.isRunning)
            #expect(data.sut.frame.count == 1)
        }

        @Test
        func testWhenPanelForcesModeShouldOverrideSystem() {
            // Arrange
            let data = TestData(accessibility: AccessibilitySettings(isReduceMotionOn: true))

            // Act
            data.sut.overrides.presentation = .interactive

            // Assert
            #expect(data.sut.mode == .interactive)
            #expect(data.driver.isRunning)
        }

        @Test
        func testWhenReduceTransparencyIsOnShouldBeMatte() {
            // Arrange
            let data = TestData(accessibility: AccessibilitySettings(isReduceTransparencyOn: true))

            // Act
            data.sut.overrides.isMatte = nil

            // Assert
            #expect(data.sut.isMatte)
            #expect(data.sut.mode == .interactive)
        }

        @Test
        func testWhenHighlightingIsReducedShouldKeepLightStill() {
            // Arrange
            let data = TestData(accessibility: AccessibilitySettings(isReduceHighlightingOn: true))
            data.sut.overrides.isVirtualTiltOn = true
            data.sut.overrides.virtualTilt = SIMD2(1, 1)

            // Act
            data.driver.run(seconds: 0.5)

            // Assert
            #expect(data.sut.frame.light == .zero)
        }
    }
}
